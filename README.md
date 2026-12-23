# Abyssal Lapidary: Much better smart auto-sort & Facet Planner

Small mods for **Abyssal Lapidary** (Steam), as a plain zip or with a manager that installs them and starts the game. [中文说明在下面](#中文说明).

**[Download the latest release](../../releases/latest)**

![Much better smart auto-sort and Facet Planner: tidy storage, best-paying ore first](images/main-en.jpg)

## Much better smart auto-sort (StorageArranger)

The game already has Auto-Sort, with sort rules, commission ore first and *Clear Space*. All of that stays. The mod adds **undo and redo**, **ascending or descending order** and **room for new ore** when it only fits after sorting.

![Illustration, sorted by size: before, ascending after the first click, descending after the second](images/order-en.jpg)

- **Same rules as the game.** It uses the settings in the game's Auto-Sort panel: stacking direction, sort rule, *Clear Space* and the cells you excluded. Ore for a current commission comes first, just like in the game.
- **Neat rows, few gaps.** It tries many variations of the game's order and keeps the one that stays closest to your sort rule, has the fewest gaps between the ores and ends in a clean edge. No space is set aside: the free cells are simply what is left behind the last ore.
- **Ascending and descending.** Click Auto-Sort once for ascending, again for descending, and so on. When something has changed in between, for example a new ore, the next click tidies up in the same direction first. Ore for a commission stays in front, and with *Clear Space* on, large ore stays ahead of small ore unless you sort by size. Smart packing has to be on.
- **Undo and redo.** Two new buttons next to Auto-Sort, or Ctrl+Z / Ctrl+Y (up to 20 steps per room).
- **Ore slides** to its new place instead of jumping. If this is all you want, take [Auto-Sort Animation](#auto-sort-animation-sortanimation) instead.
- **Free-space line** below the bar, for example "28 cells free".
- **Enhancements** group in the Auto-Sort settings, with three switches:
  - Smart packing. Turn it off to use the game's original Auto-Sort (undo still works).
  - Allow rotating ore.
  - Make room for new ore. When an ore is about to go into the storage and does not fit, but would after sorting, the storage is sorted first, with a place for the new ore. This works for everything that puts ore into the storage: buying, the workbench, the machines, the display cabinets, auctions, and ore that people bring you. If no layout makes room, the game refuses as usual; a purchase stops before you pay. Undo works here, too.
- Hotkey: **F7** sorts, **Ctrl+F7** undoes. The switches are saved in `options.txt` in the mod's folder.

![The Auto-Sort bar and settings in the game, with undo, redo and the Enhancements group](images/sort-en.jpg)

## Facet Planner (FacetPlanner)

The game already estimates what each cut of an ore is worth. The mod puts **the ores of the storage room you are looking at in one list**, best price first, and picks **the right ore for a commission**, with the hand-in price.

On the storage page that opens from the **Gem Faceting Table**:

- **A ranked list** on the right: your ores, best price first, each with the cut that pays most. Only cuts you own are used.
- **Commissions.** For accepted gem and jewellery commissions, the list shows only ores and cuts that meet the requirements (cut shape, quality, weight and so on) and what the hand-in pays. Use the arrows at the top, or Ctrl+F8, to switch between commissions and plain selling.
- **On the ores**: price tags, and the rank of the ores on the current page. Ore that does not fit the chosen commission is dimmed.
- **In an ore's info window**: what each of your cuts would bring in.
- **Best cut preselected** when you pick an ore. **Double-click** a row to start faceting it.
- **F8** hides or shows everything.

![The price list in the game: each ore with its best cut and price](images/facet-en.jpg)

Prices are the game's own estimate for a cut with a score of 100, including your sale bonus. Your actual cutting score changes the final price. In testing, a real hand-in paid exactly the predicted amount.

## Auto-Sort Animation (SortAnimation)

For players who want to keep the game's own Auto-Sort. It changes one thing: the ore slides to its new place instead of jumping there. The result is the same as without the mod, and there are no new buttons and no keys. To make it faster or slower, change `seconds` in `options.txt` in the mod's folder.

**Together with Much better smart auto-sort:** one of the two is enough, because Much better smart auto-sort has this animation built in. If you install both, they do not conflict and nothing slides twice. While Much better smart auto-sort is switched on it plays the animation, and Auto-Sort Animation does nothing. This works with every version of Much better smart auto-sort.

## Install

Choose one file from the [latest release](../../releases/latest):

| File | For whom |
| --- | --- |
| **`SmartAutoSort-FacetPlanner-with-UE4SS.zip`** | **You have no other mods.** Both mods and UE4SS, which they need. No exe. |
| `SmartAutoSort-FacetPlanner.zip` | You have UE4SS v4 or use the manager already. Only the two mods, no exe. |
| `SmartAutoSort-FacetPlanner-OneClick.zip` | You want a window to switch, update and uninstall mods. Both mods with the manager. |
| `SmartAutoSort-OneClick.zip`, `FacetPlanner-OneClick.zip` | The same with only one of the mods. |
| `SortAnimation.zip` | You only want the sliding animation, and you have UE4SS v4 or use the manager already. No exe. |
| `SortAnimation-OneClick.zip` | The same animation with the manager. |

**With UE4SS, without an exe:** exit the game. In Steam, right-click the game > Manage > Browse local files. Unpack the folder `GCMC` from the zip there, so that it merges with the one you have, and start the game as usual. Do not use this file if you have UE4SS already, because it replaces its settings and its `mods.txt`. To uninstall, delete `dwmapi.dll` and the folder `ue4ss` in `GCMC\Binaries\Win64`.

**The mods alone:** extract the zip into `GCMC\Binaries\Win64` in the same place. It only adds files in `ue4ss\Mods`. Each mod has an `enabled.txt`, so you don't need to edit `mods.txt`. To uninstall, delete the folders of the mods. If you use the [Abyssal Lapidary Mods Manager](https://github.com/lantijungh/abyssal-lapidary-mods-manager), drop the zip on its window instead.

**One-click version:** unpack the whole zip into a folder where it can stay, exit the game, open `AbyssalLapidaryModsManager.exe` in it and click **Play**. It finds the game, installs the mod and UE4SS and starts the game. To uninstall, click **…** beside the mod and then **Uninstall**. **Uninstall all…** removes every mod, and UE4SS as well if you leave the box ticked. It is made for 64-bit Windows 10 and 11 and has only been tried on Windows 11 so far.

**Update:** get the newer file and do the same again. If you began with the file that has UE4SS in it, take `SmartAutoSort-FacetPlanner.zip` for the update. Your settings are kept.

**If Windows or your antivirus complains:** the manager has no digital signature, so Windows may warn you about an unknown publisher, and some antivirus programs have taken earlier versions for malware. Please do not switch your protection off. Use one of the files without an exe instead. The release notes give the SHA-256 of every file.

To check that the mods work, open `Win64\ue4ss\UE4SS.log` and look for `[StorageArranger] ready`, `[FacetPlanner] ready` or `[SortAnimation] ready`.

## Good to know

- Tested on game version 1.0.7 (Steam build 27480323) with UE4SS v4.0.0, by one player. A game update can break it; if the game misbehaves, remove the mods first.
- The mods never edit save files. They move ore the way you would by hand, and the game saves the result as usual.
- Not tested much yet: several storage rooms, and making room for new ore.
- Making room has one gap: when you swap the ore on the workbench for another one while loose pieces lie around it, the game decides on its own what fits. Put the ore back into the storage first, then take the other one.
- Language follows the game: English and Simplified Chinese. Other languages fall back to English. To translate, copy the `en` part of `Scripts\texts.lua` in each mod and name it after the game's language code (`de`, `fr`, `ja` ...).
- All files but `SmartAutoSort-FacetPlanner.zip` and `SortAnimation.zip` contain [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0) (MIT license, see `ue4ss\LICENSE`) unchanged, except that its example mods are switched off in `mods.txt`. That is the setup these mods were tested with.

## Feedback

Report a problem or an idea [on GitHub](https://github.com/lantijungh/abyssal-lapidary-mods/issues), or in the comments on the Steam Workshop: [Much better smart auto-sort](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996286), [Facet Planner](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996316). In the manager, **Feedback** at the bottom has the same links and copies the version info for you. If you like the mods, a thumbs-up there or a star here helps others find them.

## Building the downloads

```powershell
powershell -ExecutionPolicy Bypass -File one-click\build.ps1 -Manager AbyssalLapidaryModsManager.exe
```

The manager has to be [version 2.3.0 or newer](https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases), in the folder you unpacked it to. The result is in `dist`. For a new version of a mod, raise `version` in its `mod.json`, and the new one-click version updates older ones by itself.

## Credits

The mods are by **Lanti**, [MIT license](LICENSE). The manager in the one-click versions is by Lanti too and has [its own license](https://github.com/lantijungh/abyssal-lapidary-mods-manager/blob/main/LICENSE). Its window is based on the original installer by **冬眠**, whose design and crystal artwork are used with permission and are not covered by the MIT license.

---

## 中文说明

《地渊珠宝匠》（Abyssal Lapidary）的小模组，可以下载普通的压缩包，也可以用管理器一键安装。

**[下载最新版](../../releases/latest)**

![智能整理和刻面估价：矿石排整齐，先切最值钱的](images/main-zh.jpg)

### 智能整理（StorageArranger）

游戏自带整理，能选排序规则，委托要的矿石排在前面，还能“腾空”。这些都保留，模组再加上**撤销和重做**、**升序降序切换**，以及**放不下时自动腾位**。

![示意图，按大小排序：整理前、点一次升序、再点一次降序](images/order-zh.jpg)

- **规则和原版一致。** 使用原版整理面板里的设置：堆叠方向、排序规则、“腾空”和忽略整理的格子。当前委托需要的矿石排在最前，和原版相同。
- **排得整齐，空隙少。** 在原版顺序的基础上尝试很多种摆法，选出最符合排序规则、矿石之间空隙最少、边缘最整齐的一种。不会特意腾出一块空地，空位就是最后一件矿石后面剩下的地方。
- **升序和降序。** 点一次“自动整理”是升序，再点一次是降序，循环切换。中间仓库有变化时（比如放进了新矿石），下一次点击会先按原来的方向整理好。委托需要的矿石始终在最前；打开“腾空”时，除非按大小排序，大件始终排在小件前面。需要打开“智能摆放”。
- **撤销和重做。** 按钮在“自动整理”旁边，也可以按 Ctrl+Z / Ctrl+Y（每个仓库最多 20 步）。
- **矿石会滑动**到新位置，不是瞬间跳过去。只想要这个动画的话，装[整理动画](#整理动画sortanimation)就行。
- **空位提示**显示在工具栏下方，例如“空 28 格”。
- 整理设置里多了一组 **“整理增强”**，有三个开关：
  - 智能摆放。关掉就用原版算法（仍可撤销）。
  - 允许旋转矿石。
  - 放不下时自动腾位。矿石要放进仓库、放不下、但整理后能放下时，会先自动整理，给新矿石留好位置。所有往仓库里放东西的途径都有效：买原石、工作台、各种机器、展示柜、拍卖，还有别人送来的矿石。如果怎么摆都放不下，就和原版一样放不进去；买原石的话会在付款前取消。这样的整理同样可以撤销。
- 快捷键：**F7** 整理，**Ctrl+F7** 撤销。开关状态保存在 mod 文件夹里的 `options.txt`。

![游戏里的自动整理工具栏，带撤销和重做按钮](images/sort-zh.jpg)

### 刻面估价（FacetPlanner）

游戏自带估价，能看一块矿石用各种切法值多少钱。模组把**当前仓库里的矿石放在一张表里比**，最值钱的排在最前面，还能**按委托挑矿石**，并显示交付价。

在**宝石刻面台**打开的仓库页面里：

- **右侧列表**按成品售价从高到低列出矿石，并标出每块最赚钱的切法。只算你已经掌握的切法。
- **委托。** 对已接的宝石和饰品委托，只列出满足要求（切法形状、品质、重量等）的矿石和切法，并显示交付价。用列表顶部的箭头或 Ctrl+F8 在各个委托和“不限委托”之间切换。
- **矿石上**显示价格标签和当前页的名次；不符合所选委托的矿石会变暗。
- **矿石信息窗口**里列出每种切法的价格。
- 选矿石时**自动选好最佳切法**；**双击**列表中的一行直接开始刻面。
- **F8** 显示或隐藏。

![游戏里的估价列表：每块矿石的最佳切法和价格](images/facet-zh.jpg)

价格是游戏自己对 100 分切割的估价，已经算上你的售价加成；实际切割分数会影响最终价格。测试中一次真实交付拿到的钱和预测的完全一样。

### 整理动画（SortAnimation）

适合想继续用原版“自动整理”的玩家。它只改一处：矿石会滑到新位置，不再一下子跳过去。整理结果和不装模组时一样，没有新按钮，也没有按键。想快一点或慢一点，改模组文件夹里 `options.txt` 的 `seconds`。

**和智能整理一起装：** 装一个就够了，智能整理自带这个动画。两个都装也不会冲突，矿石不会滑两次：智能整理开着时由它来放动画，整理动画什么都不做。智能整理的每个版本都适用。

### 安装

从[最新版](../../releases/latest)里选一个下载：

| 文件 | 适合谁 |
| --- | --- |
| **`SmartAutoSort-FacetPlanner-with-UE4SS.zip`** | **没有装过别的模组。** 两个模组和它们需要的 UE4SS，不带 exe |
| `SmartAutoSort-FacetPlanner.zip` | 已经装了 UE4SS v4，或者在用管理器。只有两个模组，不带 exe |
| `SmartAutoSort-FacetPlanner-OneClick.zip` | 想用窗口来开关、更新和卸载模组。两个模组加管理器 |
| `SmartAutoSort-OneClick.zip`、`FacetPlanner-OneClick.zip` | 同上，只有其中一个模组 |
| `SortAnimation.zip` | 只想要整理动画，并且已经装了 UE4SS v4，或者在用管理器。不带 exe |
| `SortAnimation-OneClick.zip` | 整理动画加管理器 |

**自带 UE4SS、不带 exe 的：** 退出游戏。在 Steam 里右键游戏 > 管理 > 浏览本地文件，把压缩包里的 `GCMC` 文件夹解压到那里，和已有的合并，再正常启动游戏。已经装过 UE4SS 的不要用这个，它会换掉你的 UE4SS 设置和 `mods.txt`。卸载时删除 `GCMC\Binaries\Win64` 里的 `dwmapi.dll` 和 `ue4ss` 文件夹。

**只有模组的：** 把 zip 解压到同一个地方的 `GCMC\Binaries\Win64`。它只会在 `ue4ss\Mods` 里添加文件。每个模组都有 `enabled.txt`，不用改 `mods.txt`。卸载时删除这些模组的文件夹。在用[地渊珠宝匠 Mods Manager](https://github.com/lantijungh/abyssal-lapidary-mods-manager)的话，把 zip 拖进它的窗口就行。

**一键启动版：** 全部解压到一个固定的文件夹，退出游戏，打开里面的 `AbyssalLapidaryModsManager.exe`，点「**一键启动**」。它会自己找到游戏，装好模组和 UE4SS，再启动游戏。卸载时点模组旁边的「**…**」，再点「**卸载**」。「**全部卸载…**」会移除所有模组，保留勾选时连 UE4SS 一起移除。适用于 64 位的 Windows 10 和 11，目前只在 Windows 11 上试过。

**更新：** 下载新的文件，照样再做一遍。第一次用的是自带 UE4SS 的文件时，更新只要下载 `SmartAutoSort-FacetPlanner.zip`。你的设置会保留。

**Windows 或杀毒软件报警时：** 管理器没有数字签名，Windows 可能提示未知发布者，有些杀毒软件还曾经把以前的版本误认成木马。请不要为此关掉防护，改用上面不带 exe 的文件就行。发布说明里有每个文件的 SHA-256，可以核对。

想确认是否生效，可以打开 `Win64\ue4ss\UE4SS.log`，找 `[StorageArranger] ready`、`[FacetPlanner] ready` 或 `[SortAnimation] ready`。

### 注意

- 只由一位玩家在游戏 1.0.7 版（Steam build 27480323）和 UE4SS v4.0.0 上测试过。游戏更新后可能失效；游戏出问题时请先移除 mod。
- mod 从不修改存档，只是像手动拖动一样移动矿石，结果由游戏照常存档。
- 测试还不多的情况：多个仓库房间、放不下时自动腾位。
- 自动腾位有一个例外：工作台上的矿石旁边还有切下来的小块时，如果直接换另一块矿石，放不放得下由游戏自己决定。先把工作台上的矿石放回仓库，再拿另一块就行。
- 界面语言跟随游戏，支持英文和简体中文，其他语言显示英文。想翻译的话，复制每个 mod 里 `Scripts\texts.lua` 的 `en` 部分，改成游戏的语言代码（`de`、`fr`、`ja` 等）再翻译即可。
- 除了 `SmartAutoSort-FacetPlanner.zip` 和 `SortAnimation.zip`，其他文件都包含原样的 [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0)（MIT 许可，见 `ue4ss\LICENSE`），只是在 `mods.txt` 里关掉了它自带的示例 mod，这也是测试时用的设置。

### 反馈

遇到问题或者有建议，可以[在 GitHub 上反馈](https://github.com/lantijungh/abyssal-lapidary-mods/issues)，也可以在创意工坊留言：[智能整理](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996286)、[刻面估价](https://steamcommunity.com/sharedfiles/filedetails/?id=3860996316)。管理器窗口下方的“反馈和评价”里有同样的链接，还能复制版本信息。觉得好用的话，在创意工坊点个赞，或者在这里点个星标，能让更多人看到。

### 自己制作这些文件

```powershell
powershell -ExecutionPolicy Bypass -File one-click\build.ps1 -Manager AbyssalLapidaryModsManager.exe
```

需要解压好的 [2.3.0 或更新的管理器](https://github.com/lantijungh/abyssal-lapidary-mods-manager/releases)，结果在 `dist` 里。模组有新版本时，提高 `mod.json` 里的 `version`，新的一键启动版就会自动更新旧版本。

### 署名和许可

模组由 **Lanti** 制作，[MIT 许可](LICENSE)。一键启动版里的管理器也由 Lanti 制作，见[它自己的许可](https://github.com/lantijungh/abyssal-lapidary-mods-manager/blob/main/LICENSE)。它的窗口沿用了**冬眠**原安装器的界面设计和水晶画面，经本人同意使用，不在 MIT 许可范围内。
