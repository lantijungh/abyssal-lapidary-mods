# Abyssal Lapidary: Much better smart auto-sort & Facet Planner

Small mods for **Abyssal Lapidary** (Steam), best installed with the [Mods Manager](https://github.com/lantijungh/abyssal-lapidary-mods-manager), also as plain zips. [中文说明在下面](#中文说明).

**[Download the latest release](../../releases/latest)**

| Mod | What it does |
| --- | --- |
| [Much better smart auto-sort](#much-better-smart-auto-sort-storagearranger) | Tidier Auto-Sort with undo, an animation and room for new ore |
| [Facet Planner](#facet-planner-facetplanner) | Which ore and which cut pays most, also for commissions |
| [Ore Marks](#ore-marks-oremarks) | Labels for your ore |
| [Auto-Sort Animation](#auto-sort-animation-sortanimation) | Only the animation, for the game's own Auto-Sort |
| [Jewellery Lock](#jewellery-lock-jewelrylock) | Jewellery and gems you want to keep are not sold by accident |
| [Gramophone](#gramophone) | Choose the music in your shop |

Jewellery Lock and Gramophone have only been tried a little in the real game so far. Back up your save before you use them: the manager has a button for it, **Back up saves**.

![Much better smart auto-sort and Facet Planner: tidy storage, best-paying ore first](images/main-en.jpg)

## Much better smart auto-sort (StorageArranger)

The game already has Auto-Sort, with sort rules, commission ore first and *Clear Space*. All of that stays. The mod adds **six more sort rules**, **undo and redo**, **ascending or descending order**, **room for new ore** when it only fits after sorting, and **an animation**: the ore slides to its new place.

![Illustration, sorted by size: before, ascending after the first click, descending after the second](images/order-en.jpg)

- **Same rules as the game.** It uses the settings in the game's Auto-Sort panel: stacking direction, sort rule, *Clear Space* and the cells you excluded. Ore for a current commission comes first, just like in the game.
- **Six more sort rules** in a second row below the game's: facetable, weight, breakage, quickening rate, corruption rate and impurity rate. The first click puts the highest first, the next one reverses the order, so the heaviest ore or the one that needs repair most is quick to find. *Facetable* starts with ore you can facet right now, then ore that needs some work first, heaviest first in each group. Ore without detected quickening counts as 0. Each storage room keeps its own rule; click one of the game's rules to go back to it.
- **Neat rows, few gaps.** It tries many variations of the game's order and keeps the one that stays closest to your sort rule, has the fewest gaps between the ores and ends in a clean edge. No space is set aside: the free cells are simply what is left behind the last ore.
- **Ascending and descending.** Click Auto-Sort once for ascending, again for descending, and so on. When something has changed in between, for example a new ore, the next click tidies up in the same direction first. Ore for a commission stays in front, and with *Clear Space* on, large ore stays ahead of small ore unless you sort by size or by one of the six new rules. Smart packing has to be on, except for the new rules.
- **Undo and redo.** Two new buttons next to Auto-Sort, or Ctrl+Z / Ctrl+Y (up to 20 steps per room).
- **Ore slides** to its new place instead of jumping. If this is all you want, take [Auto-Sort Animation](#auto-sort-animation-sortanimation) instead.
- **Free-space line** below the bar, for example "28 cells free".
- **Enhancements** group in the Auto-Sort settings, with three switches:
  - Smart packing. Turn it off to use the game's original Auto-Sort (undo still works).
  - Allow rotating ore.
  - Make room for new ore. When an ore is about to go into the storage and does not fit, but would after sorting, the storage is sorted first, with a place for the new ore. This works for everything that puts ore into the storage: buying, the workbench, the machines, the display cabinets, auctions, and ore that people bring you. If no layout makes room, the game refuses as usual; a purchase stops before you pay. To undo it, take the new ore out of the storage first.
- Hotkey: **F7** sorts, **Ctrl+F7** undoes. The switches are saved in `options.txt` in the mod's folder. To use another key, change `key_sort=F7` there and restart the game.

![The Auto-Sort settings in the game: the Enhancements group on the right is added by the mod](images/sort-en.jpg)

## Facet Planner (FacetPlanner)

The game already estimates what each cut of an ore is worth. The mod puts **the ores of the storage room you are looking at in one list**, best price first, and picks **the right ore for a commission**, with the hand-in price.

On the storage page that opens from the **Gem Faceting Table**:

- **A ranked list** on the right: your ores, best price first, each with the cut that pays most. Only cuts you own are used.
- **Commissions.** For accepted gem and jewellery commissions, the list shows only ores and cuts that meet the requirements (cut shape, quality, weight and so on) and what the hand-in pays. Use the arrows at the top, or Ctrl+F8, to switch between commissions and plain selling.
- **On the ores**: price tags, and the rank of the ores on the current page. Ore that does not fit the chosen commission is dimmed.
- **In an ore's info window**: what each of your cuts would bring in.
- **Best cut preselected** when you pick an ore. **Double-click** a row to start faceting it.
- **Quick, even with a lot of ore.** Many cuts are worked out at the same time, in the background. The results are kept in `%LOCALAPPDATA%\GCMC\Saved\FacetPlanner.txt`, not in your save, so the next time the list is there at once.
- **F8** hides or shows everything. To use another key, change `key_prices=F8` in `options.txt` in the mod's folder and restart the game. The file is there after the first start.

![In the game: prices and ranks on the ores, and the list with the best cut for each](images/facet-en.jpg)

![In the game: with a commission chosen, ores that don't fit are dimmed; the window of an ore lists the price of each cut](images/facet-request-en.jpg)

Prices are the game's own estimate for a cut with a score of 100, including your sale bonus. Your actual cutting score changes the final price. In testing, a real hand-in paid exactly the predicted amount. If another mod changes that estimate to the score it expects, the list goes by that one and says "Expected price".

## Ore Marks (OreMarks)

Put a label on an ore when you buy it, and in the storage you still know what it was for.

- **Four labels:** `1` Crush, `2` Careful, `3` Commission, `4` Keep. Point at an ore and press the key. Press it again to take the label off. The keys work at the merchant's, at the Reception Desk, in the storage and on the workbench.
- **Right click** an ore in the storage for a menu with all labels. You can rename them there and add your own, up to nine in all.
- **In the storage** every label is shown on its ore. The line at the bottom counts them. Click a label there to see only its ores.
- **Cut an ore**, and the pieces keep its label. Pieces from the crusher lose "Crush".
- Names and keys are also in `options.txt` in the mod's folder, which is there after the first start. The labels on your ores are kept in `%LOCALAPPDATA%\GCMC\Saved\OreMarks.txt`, not in your save.

## Jewellery Lock (JewelryLock)

**Only tried a little in the real game so far, so back up your save first.** Tried there: locking by preset, with the padlock and with X, the locks were still there after a restart, and a locked piece could not be registered at the auction. Not yet: selling, delivering and the Display Case. So with a valuable piece, still have a look yourself before you sell.

Puts a lock on the jewellery and faceted gems you want to keep, so that you do not sell them or hand them in by accident.

- **Jewellery Presets:** every piece in one of your presets is locked by itself. Take it out of the preset, and the lock is gone, too.
- **By hand:** click the padlock next to the name of a piece in the inventory, or point at a line of the list and press **X**. The same again unlocks it.
- **While a locked piece is chosen**, the game's button to sell it, register it as a lot, deliver it or place it in a stele says "Locked" and is off. The same goes for "Discard" and "Dismantle", if another mod adds them. Wearing it, showing it in the Display Case and setting a locked gem work as always.
- In the list, every locked piece has a small padlock at the end of its line.
- To use another key, change `key_lock=X` in `options.txt` in the mod's folder and restart the game. The file is there after the first start. What you lock and unlock by hand is kept in `%LOCALAPPDATA%\GCMC\Saved\JewelryLock.txt`, not in your save.

## Gramophone

**Only tried a little in the real game so far, so back up your save first.** Tried there: the page, its records, your own mp3, m4a, wav and flac files, the gramophone in the shop, and turning it off again. Not yet: an auction, the new buttons for the music app, and the click on the gramophone in the shop, which works in a new way since v1.0.0.

Choose the music in your shop. Press **M** anywhere in the shop, or click the gramophone on the cabinet by the wall between the Ore Workbench and the Gem Faceting Table.

- **Records:** calm music for cutting stones, from Bach to Chopin, played by real musicians and free to share. `music\credits.txt` names the musicians and the licenses.
- **Game music:** 18 pieces of the game itself, whenever you like and without the two minutes of silence between them.
- **My music:** your own files, mp3, m4a, wma, wav or flac. The page has a button that opens the folder. It is `MyMusic` in the game's folder, so updating or removing the mod leaves your songs alone.
- **Music app:** the gramophone shows what your music app is playing, for example Spotify, NetEase Cloud Music or QQ Music. The buttons on the left of that page pause it and change the song. NetEase Cloud Music and QQ Music show up once SMTC is switched on in their settings. With an app that does not show up, the buttons work like the media keys on a keyboard. If the wrong app is shown, click **Another app**.
- **At an auction and in the story** the gramophone stops, and the game plays its own music. Back in the shop it goes on.
- To use another key, change `key_music=M` in `options.txt` in the mod's folder. The volume and your last record are kept in `%LOCALAPPDATA%\GCMC\Saved\Gramophone.txt`, not in your save.

The music app needs a small library, `link\link.dll`. It asks Windows what is playing, passes on play, pause, next and previous, and makes the folder for your songs. It does not use the network and does not read or write files. Its source is beside it. Without the file everything else works as before, only that folder you have to make yourself.

## Auto-Sort Animation (SortAnimation)

For players who want to keep the game's own Auto-Sort. It changes one thing about it: the ore slides to its new place instead of jumping there. The result is the same as without the mod, and there are no new buttons and no keys. To make it faster or slower, change `seconds` in `options.txt` in the mod's folder.

**Together with Much better smart auto-sort:** one of the two is enough, because Much better smart auto-sort has this animation built in. If you install both, they do not conflict and nothing slides twice. While Much better smart auto-sort is switched on it plays the animation, and Auto-Sort Animation does nothing. This works with every version of Much better smart auto-sort.

## Install

**Recommended: with the manager.** It installs the mods and UE4SS, which they need, and lets you switch, update and uninstall each mod.

1. Get the Mods Manager, version 2.4.0 or newer, from the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996238) or from [GitHub](https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases/latest).
2. Subscribe to the mods on the Workshop, or download their zips from the [latest release](../../releases/latest). Subscribing alone does not put a mod into the game.
3. Exit the game and open the manager. It lists the mods you have subscribed to, so that you can import them, and you can drop zips on its window. Then click **Play**.

If you use WorkshopLoader already, subscribing to the mods is enough and you do not need the manager.

**Downloads** in the [latest release](../../releases/latest), all without an exe:

| File | For whom |
| --- | --- |
| `SmartAutoSort.zip`, `FacetPlanner.zip`, `OreMarks.zip`, `JewelryLock.zip`, `Gramophone.zip`, `SortAnimation.zip` | One mod each. You use the manager or have UE4SS v4 already. |
| `SmartAutoSort-FacetPlanner.zip` | The first two in one zip, likewise. |
| `SmartAutoSort-FacetPlanner-with-UE4SS.zip` | You do not want the manager and have no other mods. The first two and UE4SS. |

**With UE4SS, without the manager:** exit the game. In Steam, right-click the game > Manage > Browse local files. Unpack the folder `GCMC` from the zip there, so that it merges with the one you have, and start the game as usual. Do not use this file if you have UE4SS already, because it replaces its settings and its `mods.txt`. To uninstall, delete `dwmapi.dll` and the folder `ue4ss` in `GCMC\Binaries\Win64`.

**By hand, if you have UE4SS v4:** extract the zip into `GCMC\Binaries\Win64` in the same place. It only adds files in `ue4ss\Mods`. Each mod has an `enabled.txt`, so you don't need to edit `mods.txt`. To uninstall, delete the folders of the mods.

**Update:** the manager shows when a mod you have subscribed to has a newer version. Without it, get the newer zip and do the same again. If you began with the file that has UE4SS in it, take `SmartAutoSort-FacetPlanner.zip` for the update.

**The one-click versions** of earlier releases are no longer made, because the manager does the same. The ones you have keep working.

**If Windows or your antivirus complains about the manager:** it has no digital signature, so Windows may warn you about an unknown publisher, and some antivirus programs have taken earlier versions for malware. Please do not switch your protection off. The zips here work without it. The release notes give the SHA-256 of every file.

To check that the mods work, open `Win64\ue4ss\UE4SS.log` and look for `[StorageArranger] ready`, `[FacetPlanner] ready`, `[OreMarks] ready`, `[JewelryLock] ready`, `[Gramophone] ready` or `[SortAnimation] ready`.

## Good to know

- Tested on game version 1.0.7 (Steam build 27480323) with UE4SS v4.0.0, by one player. On 1.0.8c (Steam build 27716229) all six start without errors, and everything they need was compared with the files of the new version, but they have not been played there yet. A game update can break them; if the game misbehaves, remove the mods first.
- The mods never edit save files. They move ore the way you would by hand, and the game saves the result as usual.
- **Subscribed to a lot of mods?** The game takes everything from the Workshop for a jewellery design and reports each mod in three lines. With a dozen mods there was no room left for the designs under Steam Workshop at the Jewellery Bench. Every mod here turns those lines into one number, such as "Mods: 12", and the designs are back. One of them is enough.
- Not tested much yet: several storage rooms, making room for new ore, Ore Marks, Jewellery Lock and Gramophone, which are new.
- Not tried in the game yet: designs in the list under Steam Workshop at the Jewellery Bench (only mods were subscribed); with the six new sort rules, commission ore staying in front and a second storage room; Facet Planner working out only the changed ore again after a cut; labelling an ore in the market, and a label staying on an ore you buy; sorting a storage room that another mod has made larger; Facet Planner with a mod that changes the price estimate, and Jewellery Lock with one that adds Discard and Dismantle; the Russian, Korean and Traditional Chinese texts. Sorting by quickening, corruption or impurity rate works, but the order was not compared with the numbers on the cards.
- Making room has one gap: when you swap the ore on the workbench for another one while loose pieces lie around it, the game decides on its own what fits. Put the ore back into the storage first, then take the other one.
- Language follows the game: English, Simplified and Traditional Chinese, Russian and Korean. Other languages fall back to English. To translate, copy the `en` part of `Scripts\texts.lua` in each mod and name it after the game's language code (`de`, `fr`, `ja` ...). Corrections are welcome too, please open an issue.
- `SmartAutoSort-FacetPlanner-with-UE4SS.zip` contains [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0) (MIT license, see `ue4ss\LICENSE`) unchanged, except that its example mods are switched off in `mods.txt`. That is the setup these mods were tested with.

## Feedback

Report a problem or an idea [on GitHub](https://github.com/lantijungh/abyssal-lapidary-mods/issues), or in the comments on the Steam Workshop: [Much better smart auto-sort](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996286), [Facet Planner](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996316), [Ore Marks](https://steamcommunity.com/sharedfiles/filedetails/?id=3862146615), [Auto-Sort Animation](https://steamcommunity.com/sharedfiles/filedetails/?id=3861979150), [Jewellery Lock](https://steamcommunity.com/sharedfiles/filedetails/?id=3862526695), [Gramophone](https://steamcommunity.com/sharedfiles/filedetails/?id=3862564004). In the manager, **Feedback** at the bottom has the same links and copies the version info for you. If you like the mods, a thumbs-up there or a star here helps others find them.

## Building the downloads

```powershell
powershell -ExecutionPolicy Bypass -File packaging\build.ps1 -UE4SS UE4SS
```

`UE4SS` is the folder beside the exe of the [manager](https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases). The result is in `dist`. For a new version of a mod, raise `version` in its `mod.json`, and the manager updates older ones by itself.

## Credits

The mods are by **Lanti**, [MIT license](LICENSE). The recordings of the gramophone are not ours; who made them and under which licenses is in [credits.txt](Gramophone/music/credits.txt).

---

## 中文说明

《地渊珠宝匠》（Abyssal Lapidary）的小模组，推荐用[模组管理器](https://github.com/lantijungh/abyssal-lapidary-mods-manager)安装，也可以下载普通的压缩包。

**[下载最新版](../../releases/latest)**

| 模组 | 做什么 |
| --- | --- |
| [更好的整理](#更好的整理storagearranger) | 整理得更整齐，能撤销，有动画，放不下时自动腾位 |
| [刻面估价](#刻面估价facetplanner) | 哪块矿石、哪种切法最值钱，委托也能算 |
| [矿石标记](#矿石标记oremarks) | 给矿石贴标签 |
| [整理动画](#整理动画sortanimation) | 只要动画，整理还用原版的 |
| [首饰上锁](#首饰上锁jewelrylock) | 想留着的首饰和宝石，免得误卖误交 |
| [留声机](#留声机gramophone) | 店里放什么音乐，自己挑 |

首饰上锁和留声机在真游戏里只简单试过，用之前先备份存档，管理器里有「备份存档」。

![更好的整理和刻面估价：矿石排整齐，先切最值钱的](images/main-zh.jpg)

### 更好的整理（StorageArranger）

游戏自带整理，能选排序规则，委托要的矿石排在前面，还能“腾空”。这些都保留，模组再加上**六种新的排序规则**、**撤销和重做**、**升序降序切换**、**放不下时自动腾位**，还有**整理动画**：矿石会滑到新位置。

![示意图，按大小排序：整理前、点一次升序、再点一次降序](images/order-zh.jpg)

- **规则和原版一致。** 使用原版整理面板里的设置：堆叠方向、排序规则、“腾空”和忽略整理的格子。当前委托需要的矿石排在最前，和原版相同。
- **六种新的排序规则**，在原版的下面多了一排按钮：可刻面、重量、破损率、活化率、腐化率、杂质率。第一次点从高到低，再点一次反过来，最重的、最该修的一眼就能找到。“可刻面”把现在就能刻面的排在最前，然后是加工后能刻面的，同一类里重的在前。还没发现活化的矿石，活化率按 0 算。每个仓库各记各的，点原版的规则就换回去。
- **排得整齐，空隙少。** 在原版顺序的基础上尝试很多种摆法，选出最符合排序规则、矿石之间空隙最少、边缘最整齐的一种。不会特意腾出一块空地，空位就是最后一件矿石后面剩下的地方。
- **升序和降序。** 点一次“自动整理”是升序，再点一次是降序，循环切换。中间仓库有变化时（比如放进了新矿石），下一次点击会先按原来的方向整理好。委托需要的矿石始终在最前；打开“腾空”时，大件始终排在小件前面，按大小排序和六种新规则除外。需要打开“智能摆放”，新规则不用。
- **撤销和重做。** 按钮在“自动整理”旁边，也可以按 Ctrl+Z / Ctrl+Y（每个仓库最多 20 步）。
- **矿石会滑动**到新位置，不是瞬间跳过去。只想要这个动画的话，装[整理动画](#整理动画sortanimation)就行。
- **空位提示**显示在工具栏下方，例如“空 28 格”。
- 整理设置里多了一组 **“整理增强”**，有三个开关：
  - 智能摆放。关掉就用原版算法（仍可撤销）。
  - 允许旋转矿石。
  - 放不下时自动腾位。矿石要放进仓库、放不下、但整理后能放下时，会先自动整理，给新矿石留好位置。所有往仓库里放东西的途径都有效：买原石、工作台、各种机器、展示柜、拍卖，还有别人送来的矿石。如果怎么摆都放不下，就和原版一样放不进去；买原石的话会在付款前取消。想撤销的话，要先把新放进来的矿石拿出仓库。
- 快捷键：**F7** 整理，**Ctrl+F7** 撤销。开关状态保存在 mod 文件夹里的 `options.txt`。想换键，就改里面的 `key_sort=F7`，再重启游戏。

![游戏里的整理设置，最右边的“整理增强”是模组加的](images/sort-zh.jpg)

### 刻面估价（FacetPlanner）

游戏自带估价，能看一块矿石用各种切法值多少钱。模组把**当前仓库里的矿石放在一张表里比**，最值钱的排在最前面，还能**按委托挑矿石**，并显示交付价。

在**宝石刻面台**打开的仓库页面里：

- **右侧列表**按成品售价从高到低列出矿石，并标出每块最赚钱的切法。只算你已经掌握的切法。
- **委托。** 对已接的宝石和饰品委托，只列出满足要求（切法形状、品质、重量等）的矿石和切法，并显示交付价。用列表顶部的箭头或 Ctrl+F8 在各个委托和“不限委托”之间切换。
- **矿石上**显示价格标签和当前页的名次；不符合所选委托的矿石会变暗。
- **矿石信息窗口**里列出每种切法的价格。
- 选矿石时**自动选好最佳切法**；**双击**列表中的一行直接开始刻面。
- **矿石多也不用等很久。** 很多切法在后台同时算，算过的存在 `%LOCALAPPDATA%\GCMC\Saved\FacetPlanner.txt`，不写进存档，下次打开马上就有。
- **F8** 显示或隐藏。想换键，就改 mod 文件夹里 `options.txt` 的 `key_prices=F8`，再重启游戏。这个文件在第一次启动后出现。

![游戏里的画面：矿石上标着价格和名次，右侧列表写出每块矿石最值钱的切法](images/facet-zh.jpg)

![游戏里的画面：按委托筛选的列表，和一块矿石各种切法的售价](images/facet-request-zh.jpg)

价格是游戏自己对 100 分切割的估价，已经算上你的售价加成；实际切割分数会影响最终价格。测试中一次真实交付拿到的钱和预测的完全一样。装了会改估价的模组时，按它的预计分数算，列表底下会写“预计分数”。

### 矿石标记（OreMarks）

买矿时贴个标签，放进仓库以后还知道当初买来做什么。

- **自带四个标签：** 1 粉碎、2 精雕、3 委托、4 收藏。鼠标指着矿石按数字键就贴上，再按一次撕掉。矿商那里、接待台、仓库里、矿石加工台上都能用。
- **右键点仓库里的矿石**，弹出标签菜单。可以改名，也可以加自己的标签，一共最多九个。
- **仓库里**，标签直接显示在矿石上。底下一排写着每种有几块，点一个就只亮出这一类。
- **矿石切开以后**，碎块还带着原来的标签。从破碎机里出来的会去掉“粉碎”。
- 名字和按键也在 mod 文件夹的 `options.txt` 里，第一次启动后出现。矿石上的标签存在 `%LOCALAPPDATA%\GCMC\Saved\OreMarks.txt`，不写进存档。

### 首饰上锁（JewelryLock）

**在真游戏里只简单试过，用之前先备份存档。** 试过的：穿戴方案自动上锁、点挂锁、按 X，重启以后锁还在，锁着的登记不了拍品。没试过的：出售、交付委托和展示柜。贵重的首饰，卖之前还是自己看一眼。

给想留着的首饰和刻面宝石上锁，免得一不小心卖掉、交出去。

- **穿戴方案：** 存进方案的饰品会自己锁上。从方案里拿掉，锁也跟着没了。
- **手动锁：** 在物品栏里点名字旁边的挂锁，或者鼠标指着列表里的一行按 **X**。再来一次就解锁。
- **选中锁着的东西时**，出售、登记拍品、交付委托、放进石碑的按钮会变成「已上锁」，点不了。别的模组加的「丢弃」「拆解」也一样。穿戴、放进展示柜、镶宝石都和平时一样。
- 列表里，锁着的那几行右边有个小挂锁。
- 想换键，就改 mod 文件夹里 `options.txt` 的 `key_lock=X`，再重启游戏。这个文件在第一次启动后出现。手动锁过、解过的存在 `%LOCALAPPDATA%\GCMC\Saved\JewelryLock.txt`，不写进存档。

### 留声机（Gramophone）

**在真游戏里只简单试过，用之前先备份存档。** 试过的：面板、自带唱片、放自己的 mp3、m4a、wav 和 flac、店里那台留声机、关掉以后游戏的音乐回来。没试过的：拍卖会、新改的音乐软件按钮，还有 1.0.0 里改过的「点店里那台留声机」。

店里放什么音乐，自己挑。在店里任何地方按 **M** 就能打开，点矿石加工台和宝石刻面台中间靠墙柜子上的那台也行。

- **自带唱片：** 适合切石头时听的轻音乐，有巴赫、肖邦、格里格，都是真人演奏的，可以自由分享。谁演奏的、什么授权，写在 `music\credits.txt` 里。
- **游戏里的：** 游戏自己的 18 首曲子，想听哪首放哪首，中间也不会再停两分钟。
- **我的音乐：** 放你自己的歌，mp3、m4a、wma、wav、flac 都行。面板上有按钮直接打开文件夹。它是游戏目录里的 `MyMusic`，更新或卸载 mod 都不会动你的歌。
- **音乐软件：** 网易云音乐、QQ音乐、酷狗、Spotify 这些正在放什么，留声机上看得到，暂停和换歌按这一页左边的按钮。看不到歌名就看看软件的设置：网易云音乐打开“开启SMTC”，QQ音乐在 设置 → 常规设置 → 通知 里勾上带“SMTC”的那项。没显示出来的软件也能按，和键盘上的多媒体键一样。认错了软件，点“换一个软件”。
- **拍卖会和剧情里**留声机会停下，让游戏放自己的音乐，回到店里接着放。
- 想换键，就改 mod 文件夹里 `options.txt` 的 `key_music=M`。音量和上次放的唱片存在 `%LOCALAPPDATA%\GCMC\Saved\Gramophone.txt`，不写进存档。

接音乐软件靠一个小文件 `link\link.dll`：它问 Windows 现在在放什么，把播放、暂停、换歌传过去，再就是建好放歌的文件夹。它不联网，也不读写文件，源码就在旁边。删掉它，其他功能照常，只是放歌的文件夹要自己建。

### 整理动画（SortAnimation）

适合想继续用原版“自动整理”的玩家。整理只改一处：矿石会滑到新位置，不再一下子跳过去。整理结果和不装模组时一样，没有新按钮，也没有按键。想快一点或慢一点，改模组文件夹里 `options.txt` 的 `seconds`。

**和“更好的整理”一起装：** 装一个就够了，“更好的整理”自带这个动画。两个都装也不会冲突，矿石不会滑两次：“更好的整理”开着时由它来放动画，“整理动画”什么都不做。“更好的整理”的每个版本都适用。

### 安装

**推荐用管理器。** 它会装好模组和需要的 UE4SS，还能单独开关、更新和卸载每个模组。

1. 在[创意工坊](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996238)或 [GitHub](https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases/latest) 下载模组管理器，要 2.4.0 或更新的版本。
2. 在创意工坊订阅模组，或者从[最新版](../../releases/latest)下载它们的 zip。只订阅不会把模组装进游戏。
3. 退出游戏，打开管理器。它会列出你订阅的模组，点一下就能导入，也可以把 zip 拖进窗口。最后点「**一键启动**」。

已经在用 WorkshopLoader 的话，订阅模组就行，不需要管理器。

**[最新版](../../releases/latest)里的下载**，都不带 exe：

| 文件 | 适合谁 |
| --- | --- |
| `SmartAutoSort.zip`、`FacetPlanner.zip`、`OreMarks.zip`、`JewelryLock.zip`、`Gramophone.zip`、`SortAnimation.zip` | 每个只有一个模组：更好的整理、刻面估价、矿石标记、首饰上锁、留声机、整理动画。在用管理器，或者已经装了 UE4SS v4 |
| `SmartAutoSort-FacetPlanner.zip` | 前两个模组放在一起，其他同上 |
| `SmartAutoSort-FacetPlanner-with-UE4SS.zip` | 不想用管理器，也没有装过别的模组。前两个模组加 UE4SS |

**自带 UE4SS、不用管理器的：** 退出游戏。在 Steam 里右键游戏 > 管理 > 浏览本地文件，把压缩包里的 `GCMC` 文件夹解压到那里，和已有的合并，再正常启动游戏。已经装过 UE4SS 的不要用这个，它会换掉你的 UE4SS 设置和 `mods.txt`。卸载时删除 `GCMC\Binaries\Win64` 里的 `dwmapi.dll` 和 `ue4ss` 文件夹。

**已经有 UE4SS v4，想手动安装：** 把 zip 解压到同一个地方的 `GCMC\Binaries\Win64`。它只会在 `ue4ss\Mods` 里添加文件。每个模组都有 `enabled.txt`，不用改 `mods.txt`。卸载时删除这些模组的文件夹。

**更新：** 订阅的模组有新版时，管理器会标出来。不用管理器的话，下载新的 zip，照样再做一遍。第一次用的是自带 UE4SS 的文件时，更新只要下载 `SmartAutoSort-FacetPlanner.zip`。

**以前的一键启动版**不再制作，因为管理器已经能做同样的事。已经下载的可以继续用。

**Windows 或杀毒软件对管理器报警时：** 管理器没有数字签名，Windows 可能提示未知发布者，有些杀毒软件还曾经把以前的版本误认成木马。请不要为此关掉防护，这里的 zip 不用管理器也能装。发布说明里有每个文件的 SHA-256，可以核对。

想确认是否生效，可以打开 `Win64\ue4ss\UE4SS.log`，找 `[StorageArranger] ready`、`[FacetPlanner] ready`、`[OreMarks] ready`、`[JewelryLock] ready`、`[Gramophone] ready` 或 `[SortAnimation] ready`。

### 注意

- 只由一位玩家在游戏 1.0.7 版（Steam build 27480323）和 UE4SS v4.0.0 上测试过。在 1.0.8c 版（Steam build 27716229）里，六个都能正常启动，没有报错，用到的东西也都和新版的游戏文件对过，但还没有真正玩过。游戏更新后可能失效；游戏出问题时请先移除 mod。
- mod 从不修改存档，只是像手动拖动一样移动矿石，结果由游戏照常存档。
- **订阅的模组多？** 游戏把创意工坊里订阅的都当成饰品方案，每个模组报三行。订阅十几个，首饰工作台里「创意工坊」的饰品就被挤没了。这里的每个模组都会把这些提示缩成一个数，比如「模组 12 项」，饰品就能选了。装一个就行。
- 测试还不多的情况：多个仓库房间、放不下时自动腾位，还有刚做好的矿石标记、首饰上锁和留声机。
- 还没在游戏里试过的：「创意工坊」的列表里有饰品的时候（试的时候只订阅了模组）；用六种新规则时，委托要的矿石排在最前，还有第二个仓库；刻面估价切完一块矿石后只重新算那一块；在集市上贴标签，还有买回来以后标签还在；整理被别的模组放大的仓库；装了会改估价的模组时的刻面估价，装了会加「丢弃」「拆解」的模组时的首饰上锁；俄语、韩语和繁体中文的界面。按活化率、腐化率、杂质率能排，但没有和卡片上的数字逐块对过。
- 自动腾位有一个例外：工作台上的矿石旁边还有切下来的小块时，如果直接换另一块矿石，放不放得下由游戏自己决定。先把工作台上的矿石放回仓库，再拿另一块就行。
- 界面语言跟随游戏，支持英文、简体中文、繁体中文、俄语和韩语，其他语言显示英文。想翻译的话，复制每个 mod 里 `Scripts\texts.lua` 的 `en` 部分，改成游戏的语言代码（`de`、`fr`、`ja` 等）再翻译即可。发现译得不对，也欢迎开 issue 告诉我。
- `SmartAutoSort-FacetPlanner-with-UE4SS.zip` 里有原样的 [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0)（MIT 许可，见 `ue4ss\LICENSE`），只是在 `mods.txt` 里关掉了它自带的示例 mod，这也是测试时用的设置。

### 反馈

遇到问题或者有建议，可以[在 GitHub 上反馈](https://github.com/lantijungh/abyssal-lapidary-mods/issues)，也可以在创意工坊留言：[更好的整理](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996286)、[刻面估价](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996316)、[矿石标记](https://steamcommunity.com/sharedfiles/filedetails/?id=3862146615)、[整理动画](https://steamcommunity.com/sharedfiles/filedetails/?id=3861979150)、[首饰上锁](https://steamcommunity.com/sharedfiles/filedetails/?id=3862526695)、[留声机](https://steamcommunity.com/sharedfiles/filedetails/?id=3862564004)。管理器窗口下方的“反馈和评价”里有同样的链接，还能复制版本信息。觉得好用的话，在创意工坊点个赞，或者在这里点个星标，能让更多人看到。

### 自己制作这些文件

```powershell
powershell -ExecutionPolicy Bypass -File packaging\build.ps1 -UE4SS UE4SS
```

`UE4SS` 是[管理器](https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases)的 exe 旁边那个文件夹，结果在 `dist` 里。模组有新版本时，提高 `mod.json` 里的 `version`，管理器就会自动更新旧版本。

### 署名和许可

模组由 **Lanti** 制作，[MIT 许可](LICENSE)。留声机里的录音不是我们录的，谁演奏的、什么授权见 [credits.txt](Gramophone/music/credits.txt)。
