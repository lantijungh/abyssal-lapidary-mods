# Abyssal Lapidary: Smart Auto-Sort & Facet Planner

Two small UE4SS Lua mods for **Abyssal Lapidary** (Steam). [中文说明在下面](#中文说明).

![Smart Auto-Sort and Facet Planner: tidy storage, best-paying ore first](images/main-en.jpg)

## Smart Auto-Sort (StorageArranger)

Makes the storage page's own **Auto-Sort** button smarter:

![Illustration, sorted by size: before, ascending after the first click, descending after the second](images/order-en.jpg)

- **Same rules as the game.** It uses the settings in the game's Auto-Sort panel: stacking direction, sort rule, *Clear Space* and the cells you excluded. Ore for a current commission comes first, just like in the game.
- **Neat rows, few gaps.** It tries many variations of the game's order and keeps the one that stays closest to your sort rule, has the fewest gaps between the ores and ends in a clean edge. No space is set aside: the free cells are simply what is left behind the last ore.
- **Ascending and descending.** Click Auto-Sort once for ascending, again for descending, and so on. When something has changed in between, for example a new ore, the next click tidies up in the same direction first. Ore for a commission stays in front, and with *Clear Space* on, large ore stays ahead of small ore unless you sort by size. Smart packing has to be on.
- **Undo and redo.** Two new buttons next to Auto-Sort, or Ctrl+Z / Ctrl+Y (up to 20 steps per room).
- **Ore slides** to its new place instead of jumping.
- **Free-space line** below the bar, for example "28 cells free".
- **Enhancements** group in the Auto-Sort settings, with three switches:
  - Smart packing. Turn it off to use the game's original Auto-Sort (undo still works).
  - Allow rotating ore.
  - Make room when buying. If an ore you buy does not fit, but would after sorting, the storage is sorted as you pay, with a place for the new ore. If no layout makes room, the purchase stops before you pay.
- Hotkey: **F7** sorts, **Ctrl+F7** undoes. The switches are saved in `options.txt` in the mod's folder.

![The Auto-Sort bar and settings in the game, with undo, redo and the Enhancements group](images/sort-en.jpg)

## Facet Planner (FacetPlanner)

On the storage page that opens from the **Gem Faceting Table**:

- **A ranked list** on the right: your ores, best price first, each with the cut that pays most. Only cuts you own are used.
- **Commissions.** For accepted gem and jewellery commissions, the list shows only ores and cuts that meet the requirements (cut shape, quality, weight and so on) and what the hand-in pays. Use the arrows at the top, or Ctrl+F8, to switch between commissions and plain selling.
- **On the ores**: price tags, and the rank of the ores on the current page. Ore that does not fit the chosen commission is dimmed.
- **In an ore's info window**: what each of your cuts would bring in.
- **Best cut preselected** when you pick an ore. **Double-click** a row to start faceting it.
- **F8** hides or shows everything.

![The price list in the game: each ore with its best cut and price](images/facet-en.jpg)

Prices are the game's own estimate for a cut with a score of 100, including your sale bonus. Your actual cutting score changes the final price. In testing, a real hand-in paid exactly the predicted amount.

## Install

Game folder: `...\steamapps\common\Abyssal Lapidary\GCMC\Binaries\Win64` (in Steam: right-click the game > Manage > Browse local files, then open `GCMC\Binaries\Win64`).

Pick a file from [Releases](../../releases), extract it into the `Win64` folder and start the game:

| File | Contains | For |
| --- | --- | --- |
| `...SmartSort-FacetPlanner-...-with-UE4SS.zip` | both mods and UE4SS | **Easiest:** you don't have UE4SS yet |
| `...SmartSort-FacetPlanner-....zip` | both mods | you already use UE4SS v4 |
| `...SmartSort-....zip` | only Smart Auto-Sort | you already use UE4SS v4 |
| `...FacetPlanner-....zip` | only Facet Planner | you already use UE4SS v4 |

The zips without UE4SS only add files in `ue4ss\Mods`. Each mod has an `enabled.txt`, so you don't need to edit `mods.txt`. If you want only one mod and don't have UE4SS yet, take the first file and delete the folder of the other mod.

**Update:** close the game and extract a zip without UE4SS over the old files. Your switches are kept.

To check that it works, open `Win64\ue4ss\UE4SS.log` and look for `[StorageArranger] ready` and `[FacetPlanner] ready`.

**Uninstall:** delete the two mod folders. If you used the package with UE4SS and want it gone too, also delete `dwmapi.dll` and the `ue4ss` folder.

## Good to know

- Tested on game version 1.0.7 (Steam build 27480323) with UE4SS v4.0.0, by one player. A game update can break it; if the game misbehaves, remove the mods first.
- The mods never edit save files. They move ore the way you would by hand, and the game saves the result as usual.
- Not tested much yet: several storage rooms, and making room when buying at the bazaar.
- Language follows the game: English and Simplified Chinese. Other languages fall back to English. To translate, copy the `en` part of `Scripts\texts.lua` in each mod and name it after the game's language code (`de`, `fr`, `ja` ...).
- The package with UE4SS contains [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0) (MIT license, see `ue4ss\LICENSE`) unchanged, except that its example mods are switched off in `mods.txt`. That is the setup these mods were tested with.
- These mods were written with Claude Code, an AI coding tool, and tested in the game.

License: MIT, see [LICENSE](LICENSE).

---

## 中文说明

《地渊珠宝匠》（Abyssal Lapidary）的两个 UE4SS Lua mod。

![智能整理和刻面估价：矿石排整齐，先切最值钱的](images/main-zh.jpg)

### 智能整理（StorageArranger）

让仓库页面原版的“自动整理”按钮更好用：

![示意图，按大小排序：整理前、点一次升序、再点一次降序](images/order-zh.jpg)

- **规则和原版一致。** 使用原版整理面板里的设置：堆叠方向、排序规则、“腾空”和忽略整理的格子。当前委托需要的矿石排在最前，和原版相同。
- **排得整齐，空隙少。** 在原版顺序的基础上尝试很多种摆法，选出最符合排序规则、矿石之间空隙最少、边缘最整齐的一种。不会特意腾出一块空地，空位就是最后一件矿石后面剩下的地方。
- **升序和降序。** 点一次“自动整理”是升序，再点一次是降序，循环切换。中间仓库有变化时（比如放进了新矿石），下一次点击会先按原来的方向整理好。委托需要的矿石始终在最前；打开“腾空”时，除非按大小排序，大件始终排在小件前面。需要打开“智能摆放”。
- **撤销和重做。** 按钮在“自动整理”旁边，也可以按 Ctrl+Z / Ctrl+Y（每个仓库最多 20 步）。
- **矿石会滑动**到新位置，不是瞬间跳过去。
- **空位提示**显示在工具栏下方，例如“空 28 格”。
- 整理设置里多了一组 **“整理增强”**，有三个开关：
  - 智能摆放。关掉就用原版算法（仍可撤销）。
  - 允许旋转矿石。
  - 购买时自动腾位。买的原石放不下、但整理后能放下时，付款的同时自动整理，并给新原石留好位置。如果怎么摆都放不下，会在付款前取消购买。
- 快捷键：**F7** 整理，**Ctrl+F7** 撤销。开关状态保存在 mod 文件夹里的 `options.txt`。

![游戏里的自动整理工具栏，带撤销和重做按钮](images/sort-zh.jpg)

### 刻面估价（FacetPlanner）

在**宝石刻面台**打开的仓库页面里：

- **右侧列表**按成品售价从高到低列出矿石，并标出每块最赚钱的切法。只算你已经掌握的切法。
- **委托。** 对已接的宝石和饰品委托，只列出满足要求（切法形状、品质、重量等）的矿石和切法，并显示交付价。用列表顶部的箭头或 Ctrl+F8 在各个委托和“不限委托”之间切换。
- **矿石上**显示价格标签和当前页的名次；不符合所选委托的矿石会变暗。
- **矿石信息窗口**里列出每种切法的价格。
- 选矿石时**自动选好最佳切法**；**双击**列表中的一行直接开始刻面。
- **F8** 显示或隐藏。

![游戏里的估价列表：每块矿石的最佳切法和价格](images/facet-zh.jpg)

价格是游戏自己对 100 分切割的估价，已经算上你的售价加成；实际切割分数会影响最终价格。测试中一次真实交付拿到的钱和预测的完全一样。

### 安装

游戏文件夹：`...\steamapps\common\Abyssal Lapidary\GCMC\Binaries\Win64`（在 Steam 里右键游戏 > 管理 > 浏览本地文件，再打开 `GCMC\Binaries\Win64`）。

从 [Releases](../../releases) 选一个文件，解压到 `Win64` 文件夹，然后启动游戏：

| 文件 | 内容 | 适合 |
| --- | --- | --- |
| `...SmartSort-FacetPlanner-...-with-UE4SS.zip` | 两个 mod 和 UE4SS | **最简单：** 还没装 UE4SS |
| `...SmartSort-FacetPlanner-....zip` | 两个 mod | 已经装了 UE4SS v4 |
| `...SmartSort-....zip` | 只有智能整理 | 已经装了 UE4SS v4 |
| `...FacetPlanner-....zip` | 只有刻面估价 | 已经装了 UE4SS v4 |

不带 UE4SS 的包只会在 `ue4ss\Mods` 里添加文件。每个 mod 都有 `enabled.txt`，不用改 `mods.txt`。如果只想要一个 mod，又还没装 UE4SS，就下载第一个文件，再删掉另一个 mod 的文件夹。

**更新：** 退出游戏，把不带 UE4SS 的包解压覆盖旧文件，开关设置会保留。

想确认是否生效，可以打开 `Win64\ue4ss\UE4SS.log`，找 `[StorageArranger] ready` 和 `[FacetPlanner] ready`。

**卸载：** 删除这两个 mod 文件夹。如果用的是带 UE4SS 的包，也不想要 UE4SS 了，再删除 `dwmapi.dll` 和 `ue4ss` 文件夹。

### 注意

- 只由一位玩家在游戏 1.0.7 版（Steam build 27480323）和 UE4SS v4.0.0 上测试过。游戏更新后可能失效；游戏出问题时请先移除 mod。
- mod 从不修改存档，只是像手动拖动一样移动矿石，结果由游戏照常存档。
- 测试还不多的情况：多个仓库房间、在集市购买时自动腾位。
- 界面语言跟随游戏，支持英文和简体中文，其他语言显示英文。想翻译的话，复制每个 mod 里 `Scripts\texts.lua` 的 `en` 部分，改成游戏的语言代码（`de`、`fr`、`ja` 等）再翻译即可。
- 带 UE4SS 的包里包含原样的 [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0)（MIT 许可，见 `ue4ss\LICENSE`），只是在 `mods.txt` 里关掉了它自带的示例 mod，这也是测试时用的设置。
- 这两个 mod 是用 AI 编程工具 Claude Code 编写的，并在游戏里实际测试过。

许可：MIT，见 [LICENSE](LICENSE)。
