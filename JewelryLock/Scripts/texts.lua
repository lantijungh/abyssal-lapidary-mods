-- Everything this mod says, by language. The game's language decides; languages that are missing here get English.
-- To add one, copy the "en" part, name it after the game's language code (de, es, fr, ja, pt-BR) and translate it.
-- %s stands for something that is put in: keep all of them, in this order. Save the file as UTF-8.
return {
  en = {
    -- the padlock button next to the name of a piece, when the mouse is on it. First %s: the key, second %s: the name of a preset.
    -- One line each, about 70 letters at most
    lock = "Lock (%s): turns off the buttons to sell it or hand it in",
    unlock = "Unlock (%s)",
    auto = "Unlock (%s). Locked by itself, it is in the preset \"%s\"",
    open = "Lock (%s). You unlocked it, although it is in the preset \"%s\"",
    notSaved = "Your locks could not be saved and will be gone when you close the game",
    -- on the game's button instead of Deliver, Register as Lot, Place in Slot or Sell
    button = "Locked",
  },
  zh = {
    lock = "上锁（%s）：出售、交付的按钮会点不了",
    unlock = "解锁（%s）",
    auto = "解锁（%s）。穿戴方案「%s」里有它，自动上了锁",
    open = "上锁（%s）。穿戴方案「%s」里有它，但你解了锁",
    notSaved = "锁没能存下来，关掉游戏就没了",
    button = "已上锁",
  },
  ["zh-Hant"] = {
    lock = "上鎖（%s）：出售、交付的按鈕會點不了",
    unlock = "解鎖（%s）",
    auto = "解鎖（%s）。穿戴方案「%s」裡有它，自動上了鎖",
    open = "上鎖（%s）。穿戴方案「%s」裡有它，但你解了鎖",
    notSaved = "鎖沒能存下來，關掉遊戲就沒了",
    button = "已上鎖",
  },
  ru = {
    lock = "Закрыть на замок (%s): кнопки продажи и сдачи отключатся",
    unlock = "Снять замок (%s)",
    auto = "Снять замок (%s). Закрыто само: входит в набор «%s»",
    open = "Закрыть на замок (%s). Входит в набор «%s», но замок сняли вы",
    notSaved = "Замки не удалось сохранить, после выхода из игры они пропадут",
    button = "На замке",
  },
  ko = {
    lock = "잠그기 (%s): 판매·납품 버튼이 꺼집니다",
    unlock = "잠금 해제 (%s)",
    auto = "잠금 해제 (%s). 장비 세트 '%s'에 들어 있어 자동으로 잠겼습니다",
    open = "잠그기 (%s). 장비 세트 '%s'에 들어 있지만 직접 잠금을 풀었습니다",
    notSaved = "잠금을 저장하지 못했습니다. 게임을 끄면 사라집니다",
    button = "잠김",
  },
}
