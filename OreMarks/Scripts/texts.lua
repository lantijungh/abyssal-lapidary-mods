-- Everything this mod says, by language. The game's language decides; languages that are missing here get English.
-- To add one, copy the "en" part, name it after the game's language code (de, es, fr, ja, ko, pt-BR, ru, zh-Hant) and
-- translate it. %s and %d stand for something that is put in: keep them, in this order. Save the file as UTF-8.
return {
  en = {
    -- the names of the four labels that are there from the start, best with one short word each: what you plan to do with an ore
    marks = { "Crush", "Careful", "Commission", "Keep" },
    -- the line at the bottom of the storage
    only = "Click: show only these · Right click: rename · Point at an ore and press %s: label on or off",
    all = "Click again: show all ores",
    empty = "No ore with this label in here",
    first = "Point at an ore and press one of these keys, or right click the ore, to put a label on it",
    point = "Point at an ore first, then press the key",
    -- the menu of the right mouse button
    many = "%d selected ores",
    rename = "Rename",
    add = "Add a label of your own",
    fresh = "Up to 16 letters · Enter: save · Esc: cancel",
    back = "Up to 16 letters · Enter: save · Esc: cancel\nLeave it empty to get \"%s\" back",
    drop = "Up to 16 letters · Enter: save · Esc: cancel\nLeave it empty to delete this label, also from all ores",
    -- when something does not work
    noTyping = "Nothing can be typed here right now. You can change the names in the mod's options.txt",
    noFile = "The name could not be saved in options.txt and will be gone when you close the game",
    notSaved = "The labels could not be saved and will be gone when you close the game",
    -- at the mouse, at the merchant's and on the workbench; %s: all keys with their labels
    keys = "Press to label: %s",
    gone = "Label removed",
  },
  zh = {
    marks = { "粉碎", "精雕", "委托", "收藏" },
    only = "点一下：只亮出这一类 · 右键：改名字 · 指着矿石按 %s：贴上或撕掉",
    all = "再点一下：全部恢复",
    empty = "这里没有贴这个标签的矿石",
    first = "指着矿石按前面的键，或者右键点矿石，就能贴标签",
    point = "先把鼠标放到矿石上，再按键",
    many = "选中的 %d 块矿石",
    rename = "改名",
    add = "加一个自己的标签",
    fresh = "最多 8 个字 · 回车保存 · Esc 取消",
    back = "最多 8 个字 · 回车保存 · Esc 取消\n清空就变回“%s”",
    drop = "最多 8 个字 · 回车保存 · Esc 取消\n清空就删掉它，矿石上的也一起撕掉",
    noTyping = "现在打不了字。也可以在 mod 文件夹的 options.txt 里改名字",
    noFile = "名字没能存进 options.txt，关掉游戏就没了",
    notSaved = "标签没能存到硬盘，关掉游戏就没了",
    keys = "按键贴标签：%s",
    gone = "标签已撕掉",
  },
}
