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
static const WCHAR MANAGER[] = L"Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager";

enum { NONE, PAUSED, PLAYING };
// step: how far the way to Windows goes: 1 it does not have this, 2 it has, but gives no answer, 3 all there. error: what it said
// apps: how many of them Windows knows
typedef struct { int status, position, length, step, apps; HRESULT error; WCHAR title[160], artist[160], app[160]; } State;

static CRITICAL_SECTION lock; // around shown, counter and text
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

static int playback(void *session) {
  void *o = NULL;
  int status = 0;
  if (SUCCEEDED(CALL(session, SESSION_PLAYBACK, &o)) && o) { CALL(o, PLAYBACK_STATUS, &status); release(o); }
  return status == 4 ? PLAYING : status == 0 ? NONE : PAUSED;
}

static void ask(void *session, State *s) {
  void *o = NULL;
  word(session, SESSION_APP, s->app);
  s->status = playback(session);
  if (SUCCEEDED(CALL(session, SESSION_TIMELINE, &o)) && o) {
    LONGLONG end = 0, position = 0, updated = 0, now;
    CALL(o, TIMELINE_END, &end); CALL(o, TIMELINE_POSITION, &position); CALL(o, TIMELINE_UPDATED, &updated);
    release(o);
    GetSystemTimeAsFileTime((FILETIME *)&now);
    if (s->status == PLAYING && updated > 0 && now > updated && now - updated < 36000000000LL * 10) position += now - updated;
    if (end > 0 && position > end) position = end;
    if (position > 0) s->position = (int)(position / 10000000);
    if (end > 0) s->length = (int)(end / 10000000);
  }
  o = NULL;
  void *media = NULL;
  if (SUCCEEDED(CALL(session, SESSION_MEDIA, &o)) && finish(o, &media) && media) {
    word(media, MEDIA_TITLE, s->title);
    word(media, MEDIA_ARTIST, s->artist);
    if (!s->artist[0]) word(media, MEDIA_ALBUM_ARTIST, s->artist);
    release(media);
  }
}

static void order(void *session, int slot) {
  void *o = NULL;
  BYTE done = 0;
  if (FAILED(CALL(session, slot, &o)) || !finish(o, &done)) done = 0;
  if (!done && (slot == SESSION_PLAY || slot == SESSION_PAUSE)) { // some apps only know one button for both
    o = NULL;
    if (playback(session) == (slot == SESSION_PLAY ? PAUSED : PLAYING) && SUCCEEDED(CALL(session, SESSION_TOGGLE, &o))) finish(o, &done);
  }
}

static void press(WORD key) {
  INPUT in[2] = { { .type = INPUT_KEYBOARD, .ki = { .wVk = key, .dwFlags = KEYEVENTF_EXTENDEDKEY } },
    { .type = INPUT_KEYBOARD, .ki = { .wVk = key, .dwFlags = KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP } } };
  SendInput(2, in, sizeof in[0]);
}

static int same(const WCHAR *a, const WCHAR *b) { while (*a && *a == *b) a++, b++; return *a == *b; }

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
// waiting. next: the player wants another one, that is the next in the list and after the last one the media keys.
static WCHAR mine[160]; // the one that was used from here last, or chosen by hand
static int held; // it stays the one although it does not play. Without a name in mine: the media keys stay
static ULONGLONG used; // when that was
static int choose(void *manager, int next, State *s, void **chosen) { // 0: Windows does not answer any more
  void *list = NULL, *o = NULL;
  UINT32 n = 0;
  WCHAR current[160] = { 0 }, app[160]; // current: the one that Windows thinks of first
  int most = -1, past = !shown.app[0];
  if (FAILED(said = CALL(manager, CURRENT_SESSION, &o))) return 0;
  if (o) word(o, SESSION_APP, current);
  release(o);
  if (FAILED(said = CALL(manager, SESSIONS, &list)) || !list) return 0;
  CALL(list, LIST_SIZE, &n);
  if (next) mine[0] = 0, held = 1, used = GetTickCount64();
  for (UINT32 i = 0; i < n; i++) {
    void *session = NULL;
    if (FAILED(((HRESULT (WINAPI **)(void *, UINT32, void **))*(void **)list)[LIST_AT](list, i, &session)) || !session) continue;
    int status = playback(session);
    if (status != NONE) {
      s->apps++;
      word(session, SESSION_APP, app);
      if (next && same(app, shown.app)) past = 1;
      else if (next && past && !mine[0]) memcpy(mine, app, sizeof mine);
      int own = same(app, mine);
      if (own && status == PLAYING && GetTickCount64() - used > 2000) held = 0;
      int points = (own && (held || status == PLAYING) ? 16 : 0) + (status == PLAYING ? 8 : 0) + (own ? 4 : 0) + (browser(app) ? 0 : 2) + same(app, current);
      if (points > most) { most = points; o = *chosen; *chosen = session; session = o; }
    }
    release(session);
  }
  release(list);
  if (held && !mine[0]) { release(*chosen); *chosen = NULL; }
  return 1;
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

static DWORD WINAPI work(LPVOID unused) {
  void *factory = NULL, *manager = NULL;
  ULONGLONG last = GetTickCount64();
  int step = 0;
  RoInitialize(RO_INIT_MULTITHREADED);
  for (;;) {
    WaitForSingleObject(wake, step == 1 || step == 2 ? 3500 : 500); // this Windows does not have it, or not yet
    if (GetTickCount64() - lookedAt > 5000) continue;
    if (!manager) {
      HSTRING_HEADER header;
      HSTRING name;
      void *o = NULL;
      said = WindowsCreateStringReference(MANAGER, ARRAYSIZE(MANAGER) - 1, &header, &name);
      if (SUCCEEDED(said)) said = RoGetActivationFactory(name, &IID_Statics, &factory);
      step = SUCCEEDED(said) ? 2 : 1;
      if (step == 2 && SUCCEEDED(said = CALL(factory, REQUEST_ASYNC, &o)) && finish(o, &manager) && manager) step = 3;
      release(factory);
      factory = NULL;
    }
    State s = { 0 };
    void *session = NULL;
    LONG todo = InterlockedExchange(&orders, 0);
    if (manager && !choose(manager, todo & OTHER, &s, &session)) { release(manager); manager = NULL; step = 2; } // ask for a new one
    s.step = step;
    s.error = step < 3 ? said : 0;
    if (session) {
      if (todo & ~OTHER) { word(session, SESSION_APP, mine); held = 1; used = GetTickCount64(); }
      if (todo & PLAY) order(session, SESSION_PLAY);
      if (todo & PAUSE) order(session, SESSION_PAUSE);
      if (todo & NEXT) order(session, SESSION_NEXT);
      if (todo & PREVIOUS) order(session, SESSION_PREVIOUS);
      if (todo & TOGGLE) order(session, SESSION_TOGGLE);
      ask(session, &s);
      release(session);
    } else { // play and pause are left out: with one key for both, nobody can say what it would do
      if (todo & NEXT) press(VK_MEDIA_NEXT_TRACK);
      if (todo & PREVIOUS) press(VK_MEDIA_PREV_TRACK);
      if (todo & TOGGLE) press(VK_MEDIA_PLAY_PAUSE);
    }
    ULONGLONG now = GetTickCount64();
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
  lookedAt = GetTickCount64();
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
