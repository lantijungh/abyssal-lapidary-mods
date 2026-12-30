// Gramophone's link to the player's own music app: what is playing, and play, pause, next, previous.
// It asks Windows, which knows this from every app that shows up in its own media controls (Windows.Media.Control, Windows 10
// from version 1809 on). An app that does not show up there gets the media keys instead, as from a keyboard: play/pause, next,
// previous, only when the player clicks one of these buttons. And it makes the empty folder for the player's own songs, which
// Lua cannot. It reads and writes no files, uses no network and looks at nothing else.
//
// main.lua loads it with package.loadlib. Lua calls each function below with 255 parameters, and what counts is how many of
// them come back: that way a function can answer with a number from 0 to 255 without knowing anything about the Lua it is in.
//
// Build: see build.sh
#define WIN32_LEAN_AND_MEAN
#define COBJMACROS
#include <windows.h>
#include <roapi.h>
#include <winstring.h>

#define EXPORT __declspec(dllexport) int
typedef HRESULT (WINAPI *Method)(void *self, void *out);
#define CALL(o, slot, out) ((*(Method **)(o))[slot]((o), (out))) // method number slot of a WinRT object; the first six are the same in all

// the places of the methods, from the metadata of Windows
enum { REQUEST_ASYNC = 6, CURRENT_SESSION = 6, SESSIONS = 7, LIST_AT = 6, LIST_SIZE = 7 };
enum { SESSION_APP = 6, SESSION_MEDIA = 7, SESSION_TIMELINE = 8, SESSION_PLAYBACK = 9, SESSION_PLAY = 10, SESSION_PAUSE = 11,
  SESSION_NEXT = 16, SESSION_PREVIOUS = 17, SESSION_TOGGLE = 20 };
enum { MEDIA_TITLE = 6, MEDIA_ALBUM_ARTIST = 8, MEDIA_ARTIST = 9, PLAYBACK_STATUS = 7, TIMELINE_END = 7, TIMELINE_POSITION = 10, TIMELINE_UPDATED = 11 };
enum { ASYNC_STATUS = 7, ASYNC_ERROR = 8, ASYNC_CANCEL = 9, ASYNC_RESULTS = 8 };
static const GUID IID_Statics = { 0x2050c4ee, 0x11a0, 0x57de, { 0xae, 0xd7, 0xc9, 0x7c, 0x70, 0x33, 0x82, 0x45 } };
static const GUID IID_Info = { 0x00000036, 0, 0, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } }; // IAsyncInfo
static const GUID IID_Any = { 0, 0, 0, { 0xc0, 0, 0, 0, 0, 0, 0, 0x46 } }; // IUnknown
static const GUID IID_Agile = { 0x94ea2b94, 0xe9cc, 0x49e0, { 0xc0, 0xff, 0xee, 0x64, 0xca, 0x8f, 0x5b, 0x90 } }; // IAgileObject: any thread may call it
static const WCHAR MANAGER[] = L"Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager";
// What Windows calls a listener for: a session has another position, another status or another song, or there are other sessions.
// add, remove: the methods for it. id: TypedEventHandler<the class, the class of its news>
enum { TIME, STATUS, SONG, LIST };
static const struct { int add, remove; GUID id; } NEWS[] = {
  { 25, 26, { 0xe8bf62af, 0xfac1, 0x5fff, { 0x90, 0x53, 0x0b, 0xf1, 0x91, 0xae, 0x77, 0x7e } } }, // TimelinePropertiesChanged
  { 27, 28, { 0x2bdf1426, 0xd41f, 0x5896, { 0x89, 0x7f, 0xef, 0xc0, 0xb0, 0xfa, 0x73, 0x92 } } }, // PlaybackInfoChanged
  { 29, 30, { 0x0f2ce2b7, 0xafa7, 0x5ed0, { 0x8c, 0xb6, 0x8c, 0x40, 0xcf, 0x9b, 0x3a, 0x5f } } }, // MediaPropertiesChanged
  { 10, 11, { 0x2e2a8630, 0xdc8c, 0x530a, { 0x97, 0x46, 0xbc, 0x98, 0x4d, 0x4b, 0x02, 0x9e } } }, // SessionsChanged, of the manager
};

enum { NONE, PAUSED, PLAYING, UNKNOWN };
// step: how far the way to Windows goes: 1 it does not have this, 2 it has, but gives no answer, 3 all there. error: what it said
// apps: how many of them Windows knows
typedef struct { int status, position, length, step, apps; HRESULT error; WCHAR title[160], artist[160], app[160]; } State;

static CRITICAL_SECTION lock; // around shown, counter and text, and what the listeners write down. Never held during a call to Windows
static State shown;
static int counter; // goes up with every change, 1 to 250; 0: nothing is known yet
static char text[2048]; // what gramophone_read hands over, byte by byte
static int at;
static HANDLE wake;
enum { PLAY = 1, PAUSE = 2, NEXT = 4, PREVIOUS = 8, TOGGLE = 16, OTHER = 32 };
static volatile LONG started, orders; // orders: these bits
static volatile ULONGLONG lookedAt; // nobody has asked for some seconds? Then neither do we
static HRESULT said; // the last answer of Windows

static void release(void *o) { if (o) IUnknown_Release((IUnknown *)o); }
static int passed(ULONGLONG since, int ms) { return (LONGLONG)(GetTickCount64() - since) > ms; } // since may be newer than it seems

// waits for the end of something Windows does on the side, and takes the result
static int finish(void *operation, void *result) {
  void *info = NULL;
  int status = 0, ok = 0;
  if (!operation) return 0;
  if (SUCCEEDED(IUnknown_QueryInterface((IUnknown *)operation, &IID_Info, &info))) {
    for (int i = 0; i < 300 && SUCCEEDED(CALL(info, ASYNC_STATUS, &status)) && status == 0; i++) Sleep(10);
    if (status == 1) ok = SUCCEEDED(CALL(operation, ASYNC_RESULTS, result));
    else if (status == 3) CALL(info, ASYNC_ERROR, &said);
    else if (status == 0) ((HRESULT (WINAPI **)(void *))*(void **)info)[ASYNC_CANCEL](info);
    release(info);
  }
  release(operation);
  return ok;
}

static void word(void *o, int slot, WCHAR *out) { // a text that o has, cut to its first 159 letters
  HSTRING s = NULL;
  UINT32 n = 0;
  if (SUCCEEDED(CALL(o, slot, &s)) && s) {
    const WCHAR *p = WindowsGetStringRawBuffer(s, &n);
    if (n > 159) n = 159;
    if (n && p[n - 1] >= 0xD800 && p[n - 1] < 0xDC00) n--; // not half a letter
    for (UINT32 i = 0; i < n; i++) out[i] = p[i] < 32 ? ' ' : p[i];
    WindowsDeleteString(s);
  }
  out[n] = 0;
}

// An app that Windows shows, by its session. Its status and position are two objects that Windows keeps in the session and swaps
// for new ones on a thread of its own, without a lock. Whoever asks for them at that very moment gets one that is gone already, and
// that ends the whole game (https://github.com/microsoft/windows-rs/issues/3734). So nobody asks for them twice a second here, as
// this file did until 1.1.0. While Windows calls a listener of a session it does not swap anything in it: that is when they are read.
typedef struct App App;
typedef struct Listener { const struct Methods *methods; int kind; App *app; } Listener; // looks to Windows like a TypedEventHandler
struct App {
  App *next;
  LONG users; // we, and all listeners that Windows still has
  void *session;
  Listener listeners[LIST];
  LONGLONG tokens[LIST];
  WCHAR id[160], title[160], artist[160];
  int status, begins; // begins: it plays now, and before that it was silent for a while
  LONGLONG end, position, updated; // as Windows has them, in 1/10000000 s
  ULONGLONG silent; // since when; 0: it plays, 1: for longer than we know
  volatile LONG unread, song; // unread: bits, what no listener has told so far. song: it may be another one now
  volatile ULONGLONG told; // when a listener was called last, or when we met it
  ULONGLONG met, asked; // asked: for the song
  int slow; // it did not answer that
  volatile LONG gone;
  int points; // see choose
};
static App *apps; // in the order of Windows
// Bits: what Windows has called a listener for so far. As long as it is not known that it does so for STATUS, we also look ourselves
// every second. Nothing is swapped in there as long as no news arrive, so there is no danger in that.
static volatile LONG listens;
static volatile LONG moved; // 1: an app has come or gone

static void readStatus(App *a, void *session) {
  void *o = NULL;
  int is = 0;
  if (FAILED(CALL(session, SESSION_PLAYBACK, &o)) || !o) return;
  HRESULT ok = CALL(o, PLAYBACK_STATUS, &is);
  release(o);
  if (FAILED(ok)) return;
  is = is == 4 ? PLAYING : is == 0 ? NONE : PAUSED;
  ULONGLONG now = GetTickCount64();
  EnterCriticalSection(&lock);
  if (is != PLAYING) { if (!a->silent) a->silent = a->status == UNKNOWN ? 1 : now; }
  else {
    if (a->silent && now - a->silent > 3000) a->begins = 1; // not between two songs
    a->silent = 0;
  }
  a->status = is;
  LeaveCriticalSection(&lock);
}
static void readTime(App *a, void *session) {
  void *o = NULL;
  LONGLONG end = 0, position = 0, updated = 0;
  if (FAILED(CALL(session, SESSION_TIMELINE, &o)) || !o) return;
  CALL(o, TIMELINE_END, &end); CALL(o, TIMELINE_POSITION, &position); CALL(o, TIMELINE_UPDATED, &updated);
  release(o);
  EnterCriticalSection(&lock);
  a->end = end; a->position = position; a->updated = updated;
  LeaveCriticalSection(&lock);
}

static ULONG leave(App *a) {
  LONG users = InterlockedDecrement(&a->users);
  if (!users) HeapFree(GetProcessHeap(), 0, a);
  return users;
}
static HRESULT WINAPI queried(Listener *l, const GUID *id, void **out) {
  int yes = InlineIsEqualGUID(id, &IID_Any) || InlineIsEqualGUID(id, &IID_Agile) || InlineIsEqualGUID(id, &NEWS[l->kind].id);
  *out = yes ? l : NULL;
  if (yes && l->app) InterlockedIncrement(&l->app->users);
  return yes ? S_OK : E_NOINTERFACE;
}
static ULONG WINAPI taken(Listener *l) { return l->app ? InterlockedIncrement(&l->app->users) : 2; } // the one without an app is always there
static ULONG WINAPI dropped(Listener *l) { return l->app ? leave(l->app) : 1; }
static HRESULT WINAPI called(Listener *l, void *session, void *what) {
  App *a = l->app;
  if (!a) InterlockedExchange(&moved, 1);
  else {
    InterlockedIncrement(&a->users);
    if (!a->gone && session) {
      if (l->kind == TIME) readTime(a, session);
      else if (l->kind == STATUS) readStatus(a, session);
      else InterlockedExchange(&a->song, 1);
      InterlockedAnd(&a->unread, ~(1 << l->kind));
      InterlockedOr(&listens, 1 << l->kind);
      a->told = GetTickCount64();
    }
    leave(a);
  }
  if (l->kind != TIME) SetEvent(wake);
  return S_OK;
}
static const struct Methods {
  HRESULT (WINAPI *query)(Listener *, const GUID *, void **);
  ULONG (WINAPI *take)(Listener *), (WINAPI *drop)(Listener *);
  HRESULT (WINAPI *call)(Listener *, void *, void *);
} METHODS = { queried, taken, dropped, called };
static void listen(void *o, Listener *l, int kind, App *a, LONGLONG *token) {
  l->methods = &METHODS; l->kind = kind; l->app = a;
  if (FAILED(((HRESULT (WINAPI **)(void *, Listener *, LONGLONG *))*(void **)o)[NEWS[kind].add](o, l, token))) *token = 0;
}
static void unlisten(void *o, int kind, LONGLONG token) {
  if (token) ((HRESULT (WINAPI **)(void *, LONGLONG))*(void **)o)[NEWS[kind].remove](o, token);
}

// was: what is known about this app already, until there is news. unread: what has to be read again all the same
static App *meet(void *session, const App *was, LONG unread, int later) { // takes it over
  App *a = HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, sizeof *a);
  if (!a) { release(session); return NULL; }
  if (was) {
    EnterCriticalSection(&lock);
    memcpy(a, was, sizeof *a);
    LeaveCriticalSection(&lock);
    a->unread |= unread;
    if (unread == (1 << TIME | 1 << STATUS)) a->song = 1;
  } else { a->status = UNKNOWN; a->silent = later; a->song = 1; a->unread = 1 << TIME | 1 << STATUS; }
  a->next = NULL; a->users = 1; a->session = session;
  a->met = a->told = GetTickCount64();
  word(session, SESSION_APP, a->id);
  for (int k = 0; k < LIST; k++) listen(session, &a->listeners[k], k, a, &a->tokens[k]);
  return a;
}
static void forget(App *a) { // and all behind it
  while (a) {
    App *next = a->next;
    InterlockedExchange(&a->gone, 1);
    for (int k = 0; k < LIST; k++) unlisten(a->session, k, a->tokens[k]);
    release(a->session);
    leave(a);
    a = next;
  }
}

static int same(const WCHAR *a, const WCHAR *b) { while (*a && *a == *b) a++, b++; return *a == *b; }

// The apps that Windows knows now. unread: what has to be read again of those that are known; 0: leave them alone, if there are no
// others than before. later: this is not the first look, so one that is new has just come. The answer 0: Windows gives none
static int gather(void *manager, LONG unread, int later) {
  static void *sessions[32];
  void *list = NULL;
  WCHAR id[160];
  UINT32 n = 0, k = 0;
  if (FAILED(said = CALL(manager, SESSIONS, &list)) || !list) return 0;
  CALL(list, LIST_SIZE, &n);
  App *old = apps, *a = old;
  int others = 0;
  for (UINT32 i = 0; i < n && k < ARRAYSIZE(sessions); i++) {
    sessions[k] = NULL;
    if (FAILED(((HRESULT (WINAPI **)(void *, UINT32, void **))*(void **)list)[LIST_AT](list, i, &sessions[k])) || !sessions[k]) continue;
    word(sessions[k++], SESSION_APP, id);
    if (a && same(a->id, id)) a = a->next; else others = 1;
  }
  release(list);
  if (a || others) unread = 1 << TIME | 1 << STATUS;
  if (!unread) { while (k) release(sessions[--k]); return 1; }
  App **end = &apps;
  apps = NULL;
  for (UINT32 i = 0; i < k; i++) {
    word(sessions[i], SESSION_APP, id);
    App *was = old;
    while (was && !same(was->id, id)) was = was->next;
    App *is = meet(sessions[i], was, unread, later);
    if (was) was->id[0] = 0; // not for a second one of that name
    if (is) { *end = is; end = &is->next; }
  }
  forget(old);
  return 1;
}

static int askSong(App *a) { // 0: no answer, 1: as before, 2: another one
  void *o = NULL, *media = NULL;
  WCHAR title[160], artist[160];
  if (FAILED(CALL(a->session, SESSION_MEDIA, &o)) || !finish(o, &media) || !media) return 0;
  word(media, MEDIA_TITLE, title);
  word(media, MEDIA_ARTIST, artist);
  if (!artist[0]) word(media, MEDIA_ALBUM_ARTIST, artist);
  release(media);
  if (same(title, a->title) && same(artist, a->artist)) return 1;
  memcpy(a->title, title, sizeof title); memcpy(a->artist, artist, sizeof artist);
  return 2;
}

static void order(App *a, int slot) {
  void *o = NULL;
  BYTE done = 0;
  if (FAILED(CALL(a->session, slot, &o)) || !finish(o, &done)) done = 0;
  if (!done && (slot == SESSION_PLAY || slot == SESSION_PAUSE)) { // some apps only know one button for both
    o = NULL;
    if (a->status == (slot == SESSION_PLAY ? PAUSED : PLAYING) && SUCCEEDED(CALL(a->session, SESSION_TOGGLE, &o))) finish(o, &done);
  }
}

static void press(WORD key) {
  INPUT in[2] = { { .type = INPUT_KEYBOARD, .ki = { .wVk = key, .dwFlags = KEYEVENTF_EXTENDEDKEY } },
    { .type = INPUT_KEYBOARD, .ki = { .wVk = key, .dwFlags = KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP } } };
  SendInput(2, in, sizeof in[0]);
}

static int browser(const WCHAR *app) {
  static const WCHAR *const names[] = { L"chrome", L"msedge", L"firefox", L"308046b0af4a39cb", L"opera", L"brave", L"vivaldi", L"browser", L"360se" };
  for (int i = 0; i < (int)ARRAYSIZE(names); i++) for (const WCHAR *p = app; *p; p++) {
    int k = 0;
    while (names[i][k] && (p[k] | 32) == names[i][k]) k++;
    if (!names[i][k]) return 1;
  }
  return 0;
}

// Several apps can be there at once. The one that the player has used from here last stays the one, as long as it plays or was
// paused from here. If there is none, it is one that plays, and rather a music app than a browser, where an old video may be
// waiting. next: the player wants another one, that is the next in the list and after the last one the media keys. Both, what was
// paused from here and the media keys, last until another music app begins to play.
static WCHAR mine[160]; // the one that was used from here last, or chosen by hand
static int held; // it stays the one although it does not play. Without a name in mine: the media keys stay
static ULONGLONG used; // when that was
static App *choose(void *manager, int next, int *count) {
  App *best = NULL;
  ULONGLONG now = GetTickCount64();
  int most = -1, equals = 0, past = !shown.app[0];
  if (next) mine[0] = 0, held = 1, used = now;
  for (App *a = apps; a; a = a->next) if (a->begins) {
    a->begins = 0;
    if (!next && !same(a->id, mine) && (!mine[0] || !browser(a->id))) held = 0;
  }
  for (App *a = apps; a; a = a->next) {
    if (a->status == NONE) continue;
    ++*count;
    if (next && same(a->id, shown.app)) past = 1;
    else if (next && past && !mine[0]) memcpy(mine, a->id, sizeof mine);
    int own = same(a->id, mine), plays = a->status == PLAYING;
    if (own && plays && now - used > 2000) held = 0;
    int points = (own && (held || plays) ? 8 : 0) + (plays ? 4 : 0) + (own ? 2 : 0) + !browser(a->id);
    a->points = points;
    if (points > most) { most = points; best = a; equals = 0; } else if (points == most) equals = 1;
  }
  if (held && !mine[0]) return NULL;
  if (equals) { // the one that Windows thinks of first
    void *o = NULL;
    WCHAR current[160] = { 0 };
    if (SUCCEEDED(CALL(manager, CURRENT_SESSION, &o)) && o) word(o, SESSION_APP, current);
    release(o);
    for (App *a = best; a; a = a->next) if (a->points == most && a->status != NONE && same(a->id, current)) return a;
  }
  return best;
}

static void fill(App *a, State *s) {
  LONGLONG now;
  GetSystemTimeAsFileTime((FILETIME *)&now);
  EnterCriticalSection(&lock);
  LONGLONG end = a->end, position = a->position, updated = a->updated;
  s->status = a->status == UNKNOWN ? PAUSED : a->status;
  LeaveCriticalSection(&lock);
  if (s->status == PLAYING && updated > 0 && now > updated && now - updated < 36000000000LL * 10) position += now - updated;
  if (end > 0 && position > end) position = end;
  if (position > 0) s->position = (int)(position / 10000000);
  if (end > 0) s->length = (int)(end / 10000000);
  memcpy(s->title, a->title, sizeof s->title);
  memcpy(s->artist, a->artist, sizeof s->artist);
  memcpy(s->app, a->id, sizeof s->app);
}

static void publish(const State *s, ULONGLONG since) { // since: milliseconds from the last time
  EnterCriticalSection(&lock);
  int expected = shown.position + (shown.status == PLAYING ? (int)(since / 1000) : 0), off = s->position - expected;
  if (!counter || s->status != shown.status || s->length != shown.length || s->step != shown.step || s->apps != shown.apps || s->error != shown.error || off > 3 || off < -3
    || !same(s->title, shown.title) || !same(s->artist, shown.artist) || !same(s->app, shown.app)) {
    shown = *s;
    counter = counter % 250 + 1;
  } else shown.position = s->position;
  LeaveCriticalSection(&lock);
}

static LONGLONG list; // the token of the listener for all sessions
static void *request(int *step) { // the manager, which knows them all
  static Listener everybody;
  HSTRING_HEADER header;
  HSTRING name;
  void *factory = NULL, *manager = NULL, *o = NULL;
  said = WindowsCreateStringReference(MANAGER, ARRAYSIZE(MANAGER) - 1, &header, &name);
  if (SUCCEEDED(said)) said = RoGetActivationFactory(name, &IID_Statics, &factory);
  *step = SUCCEEDED(said) ? 2 : 1;
  if (*step == 1) return NULL;
  HMODULE it; // its threads may still be busy in that file when the last of our things is gone, so it stays in memory
  GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_PIN | GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, (LPCWSTR)(void *)(*(Method **)factory)[REQUEST_ASYNC], &it);
  if (SUCCEEDED(said = CALL(factory, REQUEST_ASYNC, &o)) && finish(o, &manager) && manager) *step = 3;
  release(factory);
  InterlockedExchange(&listens, 0);
  if (manager) listen(manager, &everybody, LIST, NULL, &list);
  return manager;
}
static void *dismiss(void *manager) { unlisten(manager, LIST, list); release(manager); return NULL; }

static DWORD WINAPI work(LPVOID unused) {
  void *manager = NULL;
  ULONGLONG now, last = GetTickCount64(), good = 0, looked = 0, ordered = 0; // good: when the manager was new, or knew an app
  DWORD patience = 0; // for a manager that knows nobody
  int step = 0, later = 0, soon = 0; // later: not the first look since somebody asks. soon: the next one in a moment
  RoInitialize(RO_INIT_MULTITHREADED);
  for (;;) {
    WaitForSingleObject(wake, step == 1 || step == 2 ? 3500 : soon ? 100 : 500); // this Windows does not have it, or not yet
    Sleep(20); // news come in twos and threes
    now = GetTickCount64();
    if (passed(lookedAt, 5000)) { // nobody asks any more, and what was chosen from here is over
      forget(apps);
      apps = NULL; later = held = 0; ordered = 0; patience = 0;
      continue;
    }
    soon = 0;
    if (ordered && now - ordered > 2500) { // that should have changed something, and Windows should have said so
      int told = 0;
      for (App *a = apps; a; a = a->next) told |= a->told >= ordered;
      if (!told) InterlockedExchange(&listens, 0);
      ordered = 0;
    }
    for (int tries = 0; tries < 2; tries++) {
      if (!manager) { manager = request(&step); good = now; looked = 0; }
      if (!manager) break;
      int change = moved && (!later || now - looked > 300);
      if (moved && !change) soon = 1;
      int alone = !(listens & 1 << STATUS);
      if (!later || change || now - looked > (alone ? 900 : 10000)) {
        if (change) InterlockedExchange(&moved, 0);
        LONG unread = change || !later ? 1 << TIME | 1 << STATUS : alone ? (1 << TIME | 1 << STATUS) & ~listens : 0;
        if (!gather(manager, unread, later)) { manager = dismiss(manager); step = 2; continue; } // it does not answer any more
        looked = now; later = 1;
      }
      if (apps) { good = now; patience = 10000; }
      if (now - good < patience || good == now) break;
      patience = !patience ? 10000 : patience < 150000 ? patience * 2 : 300000; // it may have gone stale. But not a new one every time
      manager = dismiss(manager);
    }
    int unknown = 0;
    for (App *a = apps; a; a = a->next) {
      int quiet = passed(a->told, 300) || passed(a->met, 1000); // nothing happens there at the moment
      for (int k = TIME; k <= STATUS; k++) if (a->unread & 1 << k && (quiet || !(listens & 1 << k))) {
        InterlockedAnd(&a->unread, ~(1 << k));
        if (k == TIME) readTime(a, a->session); else readStatus(a, a->session);
      }
      if (a->unread) { soon = 1; unknown |= a->status == UNKNOWN; }
    }
    if (unknown) continue;
    State s = { 0 };
    LONG todo = InterlockedExchange(&orders, 0);
    App *a = manager ? choose(manager, todo & OTHER, &s.apps) : NULL;
    s.step = step;
    s.error = step < 3 ? said : 0;
    if (a) {
      if (todo & ~OTHER) { memcpy(mine, a->id, sizeof mine); held = 1; used = ordered = GetTickCount64(); }
      if (todo & PLAY) order(a, SESSION_PLAY);
      if (todo & PAUSE) order(a, SESSION_PAUSE);
      if (todo & NEXT) order(a, SESSION_NEXT);
      if (todo & PREVIOUS) order(a, SESSION_PREVIOUS);
      if (todo & TOGGLE) order(a, SESSION_TOGGLE);
      if (passed(a->asked, a->slow ? 5000 : a->song ? 500 : listens & 1 << SONG ? 10000 : 900)) { // the last two only to be sure
        LONG told = InterlockedExchange(&a->song, 0);
        ULONGLONG before = GetTickCount64();
        int got = askSong(a);
        a->asked = GetTickCount64();
        a->slow = !got && a->asked - before > 1000;
        if (!got) InterlockedExchange(&a->song, 1);
        else if (got == 2 && !told) InterlockedExchange(&listens, 0); // Windows should have said so
      }
      if (a->song) soon = 1;
      fill(a, &s);
    } else { // play and pause are left out: with one key for both, nobody can say what it would do
      if (todo & NEXT) press(VK_MEDIA_NEXT_TRACK);
      if (todo & PREVIOUS) press(VK_MEDIA_PREV_TRACK);
      if (todo & TOGGLE) press(VK_MEDIA_PLAY_PAUSE);
    }
    now = GetTickCount64();
    publish(&s, now - last);
    last = now;
  }
  return 0;
}

static int utf8(const WCHAR *from, int to) { // into text, from there on
  int n = WideCharToMultiByte(CP_UTF8, 0, from, -1, text + to, (int)sizeof text - to - 1, NULL, NULL);
  return n > 0 ? to + n - 1 : to;
}
static int number(unsigned v, int to) {
  char digits[12];
  int n = 0;
  do { digits[n++] = (char)('0' + v % 10); v /= 10; } while (v);
  while (n) text[to++] = digits[--n];
  text[to++] = '\n';
  return to;
}

// has something changed? The answer is another number then. The first call starts it all
EXPORT gramophone_look(void *lua) {
  ULONGLONG now = GetTickCount64(), before = lookedAt;
  lookedAt = now;
  if (now - before > 5000) SetEvent(wake);
  if (InterlockedExchange(&started, 1) == 0) {
    HMODULE me;
    // this file has to stay in memory as long as its thread runs, also when Lua is started anew
    GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_PIN | GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, (LPCWSTR)(void *)work, &me);
    HANDLE thread = CreateThread(NULL, 0, work, NULL, 0, NULL);
    if (thread) CloseHandle(thread);
  }
  EnterCriticalSection(&lock);
  int c = counter;
  LeaveCriticalSection(&lock);
  return c;
}
// status, position, length, title, artist, app, step, error and apps, a line each; the next byte with every call, 0 at the end
EXPORT gramophone_read(void *lua) {
  if (!at) {
    EnterCriticalSection(&lock);
    int n = number(shown.length, number(shown.position, number(shown.status, 0)));
    n = utf8(shown.title, n); text[n++] = '\n';
    n = utf8(shown.artist, n); text[n++] = '\n';
    n = utf8(shown.app, n); text[n++] = '\n';
    text[number(shown.apps, number(shown.error, number(shown.step, n)))] = 0;
    LeaveCriticalSection(&lock);
  }
  int c = (unsigned char)text[at];
  at = c ? at + 1 : 0;
  return c;
}
static int tell(LONG bit) { InterlockedOr(&orders, bit); lookedAt = GetTickCount64(); SetEvent(wake); return 0; }
EXPORT gramophone_play(void *lua) { return tell(PLAY); }
EXPORT gramophone_pause(void *lua) { return tell(PAUSE); }
EXPORT gramophone_next(void *lua) { return tell(NEXT); }
EXPORT gramophone_previous(void *lua) { return tell(PREVIOUS); }
EXPORT gramophone_toggle(void *lua) { return tell(TOGGLE); } // play if it is silent, pause if it plays
EXPORT gramophone_other(void *lua) { return tell(OTHER); } // another app

// The folder for the player's own songs: MyMusic beside the game's folder GCMC, where no update and no mod manager gets at it.
// 1: it is there now, 0: it is not
EXPORT gramophone_folder(void *lua) {
  static const WCHAR inside[] = L"\\GCMC\\Binaries\\Win64\\", name[] = L"\\MyMusic";
  enum { INSIDE = ARRAYSIZE(inside) - 1 };
  WCHAR path[1024]; // of the game's exe at first
  int n = (int)GetModuleFileNameW(NULL, path, 1000);
  if (n >= 1000) return 0;
  while (n && path[n - 1] != '\\') n--;
  if (n <= INSIDE || CompareStringOrdinal(path + n - INSIDE, INSIDE, inside, INSIDE, TRUE) != CSTR_EQUAL) return 0;
  memcpy(path + n - INSIDE, name, sizeof name);
  CreateDirectoryW(path, NULL); // or it is there already
  DWORD is = GetFileAttributesW(path);
  return is != INVALID_FILE_ATTRIBUTES && (is & FILE_ATTRIBUTE_DIRECTORY) != 0;
}

BOOL WINAPI DllMain(HINSTANCE me, DWORD why, LPVOID unused) {
  if (why == DLL_PROCESS_ATTACH) {
    DisableThreadLibraryCalls(me);
    InitializeCriticalSection(&lock);
    wake = CreateEventW(NULL, FALSE, FALSE, NULL);
  }
  return TRUE;
}

// the compiler wants these two, and there is no other library in here
void *memcpy(void *to, const void *from, size_t n) { __movsb(to, from, n); return to; }
void *memset(void *to, int v, size_t n) { __stosb(to, (unsigned char)v, n); return to; }
