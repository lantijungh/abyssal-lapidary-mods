-- Everything this mod says, by language. The game's language decides; languages that are missing here get English.
-- To add one, copy the "en" part, name it after the game's language code (de, es, fr, ja, ko, pt-BR, ru, zh-Hant) and
-- translate it. %d stands for a number, %s for a price or a key: keep every one of them, in the same order. Save the file as UTF-8.
return {
  en = {
    -- the list: its title, and what stands below it
    any = "For Sale",
    commission = "Commission",
    highest = "Highest price first",
    nothingFits = "No ore fits your commissions yet",
    mainStone = "Main stone",
    unchecked = "%d more to check yourself",
    sale = "sale %s",
    -- the bottom of the list; there is room for about 30 letters
    working = "Calculating %d / %d",
    reward100 = "Reward at score 100 · %s: hide",
    price100 = "Price at score 100 · %s: hide",
    mouse = "Click: mark · Double-click: cut",
    noCuts = "You have no cuts yet",
    noOre = "No ore to facet",
    noMatch = "No matching ore",
    -- in the window of an ore
    rewards = "Reward by cut",
    prices = "Price by cut",
    sell = "Sale · ",
    unfit = "Requirements not met",
    noUsable = "No usable cut",
    expired = "Commission expired",
    -- what a commission asks for; the game's own words are used where it has some
    cut = "Cut",
    someCut = "a specific one",
    weight = "Net Weight",
    quality = "Quality",
    grade = "Cut Grade",
    is = ": ",                                      -- between a requirement and its value
    comma = ", ",                                   -- between two minerals
    drop = { "Main Stone ", "Min. ", " (Any)" },    -- words of the game that the list has no room for
    dropTitle = " Commission",                      -- the same for the name of a commission
    dropCut = " Cut",                               -- and at the end of the name of a cut
    withQuality = false,                            -- true: the quality stands in front of the mineral, not only as a colour
    nameSize = 11, wider = 8,                       -- letters of the names, and extra width of the list
  },

  zh = {
    any = "不限委托",
    commission = "委托",
    highest = "售价从高到低",
    nothingFits = "已接的委托暂无合适矿石",
    mainStone = "主石要求",
    unchecked = "另有 %d 项要自行确认",
    sale = "售 %s",
    working = "计算中 %d / %d",
    reward100 = "100 分切割的交付价 · %s 隐藏",
    price100 = "100 分切割的售价 · %s 隐藏",
    mouse = "单击标记 · 双击直接刻面",
    noCuts = "还没有可用的切法",
    noOre = "没有能刻面的矿石",
    noMatch = "没有符合要求的矿石",
    rewards = "各切法交付价",
    prices = "各切法售价",
    sell = "出售 · ",
    unfit = "不符合委托",
    noUsable = "没有可用的切法",
    expired = "委托已失效",
    cut = "切法",
    someCut = "指定",
    weight = "净重",
    quality = "品质",
    grade = "切法品级",
    is = " ",
    comma = "、",
    drop = { "主石", "最低", "（任一）" },
    dropTitle = "",
    dropCut = "",
    withQuality = true,
    nameSize = 12, wider = 0,
  },
}
