.pragma library

var _lunarInfo = [
    0x04bd8,0x04ae0,0x0a570,0x054d5,0x0d260,0x0d950,0x16554,0x056a0,0x09ad0,0x055d2,
    0x04ae0,0x0a5b6,0x0a4d0,0x0d250,0x1d255,0x0b540,0x0d6a0,0x0ada2,0x095b0,0x14977,
    0x04970,0x0a4b0,0x0b4b5,0x06a50,0x06d40,0x1ab54,0x02b60,0x09570,0x052f2,0x04970,
    0x06566,0x0d4a0,0x0ea50,0x06e95,0x05ad0,0x02b60,0x186e3,0x092e0,0x1c8d7,0x0c950,
    0x0d4a0,0x1d8a6,0x0b550,0x056a0,0x1a5b4,0x025d0,0x092d0,0x0d2b2,0x0a950,0x0b557,
    0x06ca0,0x0b550,0x15355,0x04da0,0x0a5b0,0x14573,0x052b0,0x0a9a8,0x0e950,0x06aa0,
    0x0aea6,0x0ab50,0x04b60,0x0aae4,0x0a570,0x05260,0x0f263,0x0d950,0x05b57,0x056a0,
    0x096d0,0x04dd5,0x04ad0,0x0a4d0,0x0d4d4,0x0d250,0x0d558,0x0b540,0x0b6a0,0x195a6,
    0x095b0,0x049b0,0x0a974,0x0a4b0,0x0b27a,0x06a50,0x06d40,0x0af46,0x0ab60,0x09570,
    0x04af5,0x04970,0x064b0,0x074a3,0x0ea50,0x06b58,0x05ac0,0x0ab60,0x096d5,0x092e0,
    0x0c960,0x0d954,0x0d4a0,0x0da50,0x07552,0x056a0,0x0abb7,0x025d0,0x092d0,0x0cab5,
    0x0a950,0x0b4a0,0x0baa4,0x0ad50,0x055d9,0x04ba0,0x0a5b0,0x15176,0x052b0,0x0a930,
    0x07954,0x06aa0,0x0ad50,0x05b52,0x04b60,0x0a6e6,0x0a4e0,0x0d260,0x0ea65,0x0d530,
    0x05aa0,0x076a3,0x096d0,0x04afb,0x04ad0,0x0a4d0,0x1d0b6,0x0d250,0x0d520,0x0dd45,
    0x0b5a0,0x056d0,0x055b2,0x049b0,0x0a577,0x0a4b0,0x0aa50,0x1b255,0x06d20,0x0ada0,
    0x14b63,0x09370,0x049f8,0x04970,0x064b0,0x168a6,0x0ea50,0x06b20,0x1a6c4,0x0aae0,
    0x0a2e0,0x0d2e3,0x0c960,0x0d557,0x0d4a0,0x0da50,0x05d55,0x056a0,0x0a6d0,0x055d4,
    0x052d0,0x0a9b8,0x0a950,0x0b4a0,0x0b6a6,0x0ad50,0x055a0,0x0aba4,0x0a5b0,0x052b0,
    0x0b273,0x06930,0x07337,0x06aa0,0x0ad50,0x14b55,0x04b60,0x0a570,0x054e4,0x0d160,
    0x0e968,0x0d520,0x0daa0,0x16aa6,0x056d0,0x04ae0,0x0a9d4,0x0a2d0,0x0d150,0x0f252,
    0x0d520,
    0x0ad60,0x05766,0x09370,0x04970,0x06974,0x054b0,0x06a50,0x07a53,0x06aa0,
    0x1aaa7,0x0aad0,0x052e0,0x0cae5,0x0a960,0x0d4a0,0x1e4a4,0x0d950,0x05abb,0x056a0,
    0x0a6d0,0x151d6,0x052d0,0x0a8d0,0x1d155,0x0b2a0,0x0b550,0x06d52,0x055a0,0x1a5a7,
    0x0a5b0,0x052b0,0x0a975,0x068b0,0x07290,0x0baa4,0x06b50,0x02dbb,0x04b60,0x0a570,
    0x052e6,0x0d160,0x0e8b0,0x06d25,0x0da90,0x05b50,0x036d3,0x02ae0,0x0a3d7,0x0a2d0,
    0x0d150,0x0d556,0x0b520,0x0d690,0x155a4,0x055b0,0x02afa,0x045b0,0x0a2b0,0x0aab6,
    0x0a950,0x0b4a0,0x1b2a5,0x0ad50,0x055b0,0x02b73,0x04570,0x06377,0x052b0,0x06950,
    0x06d56,0x05aa0,0x0ab50,0x056d4,0x04ae0,0x0a570,0x06562,0x0d2a0,0x0eaa6,0x0d550,
    0x05aa0,0x0aea5,0x0a6d0,0x04ae0,0x0aab3,0x0a4d0,0x0d2b7,0x0b290,0x0b550,0x15556,
    0x02da0,0x095d0,0x145b4,0x049b0,0x0a4f9,0x064b0,0x06a90,0x0b696,0x06b50,0x02b60,
    0x09b64
]

var _lunarEndYear = 1900 + _lunarInfo.length - 1

var _jieqiNames = [
    "小寒","大寒","立春","雨水","惊蛰","春分","清明","谷雨",
    "立夏","小满","芒种","夏至","小暑","大暑","立秋","处暑",
    "白露","秋分","寒露","霜降","立冬","小雪","大雪","冬至"
]
var _jieqiMonth = [1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12]
var _jieqiC20 = [6.11,20.84,4.6295,19.4599,6.3826,21.4155,5.59,20.888,6.318,21.86,6.5,22.2,7.928,23.65,8.35,23.95,8.44,23.822,9.098,24.218,8.218,23.08,7.9,22.6]
var _jieqiC21 = [5.4055,20.12,3.87,18.73,5.63,20.646,4.81,20.1,5.52,21.04,5.678,21.37,7.108,22.83,7.5,23.13,7.646,23.042,8.318,23.438,7.438,22.36,7.18,21.94]
var _jieqiC19 = [5.4055,20.12,3.87,18.73,5.63,20.646,4.81,20.1,5.52,21.04,5.678,21.37,7.108,22.83,7.5,23.13,7.646,23.042,8.318,23.438,7.438,22.36,7.18,21.94]

var _yueMing = ["正","二","三","四","五","六","七","八","九","十","冬","腊"]
var _riMing = [
    "初一","初二","初三","初四","初五","初六","初七","初八","初九","初十",
    "十一","十二","十三","十四","十五","十六","十七","十八","十九","二十",
    "廿一","廿二","廿三","廿四","廿五","廿六","廿七","廿八","廿九","三十"
]
var _shiChen = ["子","丑","寅","卯","辰","巳","午","未","申","酉","戌","亥"]
var _tianGan = ["甲","乙","丙","丁","戊","己","庚","辛","壬","癸"]
var _diZhi = ["子","丑","寅","卯","辰","巳","午","未","申","酉","戌","亥"]
var _keMing = ["初刻","一刻","二刻","三刻","四刻","五刻","六刻","七刻"]
var _shengXiao = ["鼠","牛","虎","兔","龙","蛇","马","羊","猴","鸡","狗","猪"]

var _guasHoutian = [
    { name: "离", lines: [1, 0, 1], element: "火", tip: "心火当令" },
    { name: "巽", lines: [0, 0, 1], element: "木", tip: "风木疏泄" },
    { name: "震", lines: [1, 0, 0], element: "木", tip: "肝气升发" },
    { name: "艮", lines: [0, 1, 1], element: "土", tip: "脾胃宜温" },
    { name: "坎", lines: [0, 1, 0], element: "水", tip: "肾水宜藏" },
    { name: "乾", lines: [1, 1, 1], element: "金", tip: "肺金收敛" },
    { name: "兑", lines: [1, 1, 0], element: "金", tip: "肺气肃降" },
    { name: "坤", lines: [0, 0, 0], element: "土", tip: "脾土运化" }
]
var _guasXiantian = [
    { name: "乾", lines: [1, 1, 1], element: "金", tip: "天行健" },
    { name: "兑", lines: [1, 1, 0], element: "金", tip: "泽润万物" },
    { name: "离", lines: [1, 0, 1], element: "火", tip: "火明丽" },
    { name: "震", lines: [1, 0, 0], element: "木", tip: "雷动生" },
    { name: "坤", lines: [0, 0, 0], element: "土", tip: "地势坤" },
    { name: "艮", lines: [0, 1, 1], element: "土", tip: "山止安" },
    { name: "坎", lines: [0, 1, 0], element: "水", tip: "水流险" },
    { name: "巽", lines: [0, 0, 1], element: "木", tip: "风入畅" }
]
var _scToHoutian = [4, 3, 3, 2, 1, 1, 0, 7, 7, 6, 5, 5]
var _jingLuo = [
    { name: "胆", tip: "足少阳" }, { name: "肝", tip: "足厥阴" },
    { name: "肺", tip: "手太阴" }, { name: "大肠", tip: "手阳明" },
    { name: "胃", tip: "足阳明" }, { name: "脾", tip: "足太阴" },
    { name: "心", tip: "手少阴" }, { name: "小肠", tip: "手太阳" },
    { name: "膀胱", tip: "足太阳" }, { name: "肾", tip: "足少阴" },
    { name: "心包", tip: "手厥阴" }, { name: "三焦", tip: "手少阳" }
]
var _wuXing = [
    { name: "木", tip: "生发条达", color: "#4CD964" },
    { name: "火", tip: "炎上光明", color: "#FF453A" },
    { name: "土", tip: "生化载物", color: "#FFD60A" },
    { name: "金", tip: "清肃收敛", color: "#E8E8ED" },
    { name: "水", tip: "润下潜藏", color: "#64D2FF" }
]
var _qiMen = [
    { name: "天英", tip: "南方火", num: 9 },
    { name: "天辅", tip: "东南木", num: 4 },
    { name: "天冲", tip: "东方木", num: 3 },
    { name: "天任", tip: "东北土", num: 8 },
    { name: "天蓬", tip: "北方水", num: 1 },
    { name: "天心", tip: "西北金", num: 6 },
    { name: "天柱", tip: "西方金", num: 7 },
    { name: "天芮", tip: "西南土", num: 2 },
    { name: "天禽", tip: "中宫土", num: 5 }
]
var _siXiang = [
    { name: "朱雀", tip: "南方火", short: "雀" },
    { name: "白虎", tip: "西方金", short: "虎" },
    { name: "玄武", tip: "北方水", short: "武" },
    { name: "青龙", tip: "东方木", short: "龙" }
]
var _luoShu = [
    { n: 4, name: "巽", color: "#34C759" },
    { n: 9, name: "离", color: "#BF5AF2" },
    { n: 2, name: "坤", color: "#1C1C1E" },
    { n: 3, name: "震", color: "#32ADE6" },
    { n: 5, name: "中", color: "#FFD60A" },
    { n: 7, name: "兑", color: "#FF453A" },
    { n: 8, name: "艮", color: "#F5F5F7" },
    { n: 1, name: "坎", color: "#FFFFFF" },
    { n: 6, name: "乾", color: "#E8E8ED" }
]
var _ziBai = ["一白","二黑","三碧","四绿","五黄","六白","七赤","八白","九紫"]

var THEME_CLOCK = 0
var THEME_HOUTIAN = 1
var THEME_XIANTIAN = 2
var THEME_HELO = 3
var THEME_SHICHEN = 4
var THEME_JIEQI = 5
var THEME_QIMEN = 6
var THEME_SIXIANG = 7
var THEME_COUNT = 8

var _themeNames = [
    "时钟","后天八卦","先天八卦","河洛",
    "十二辰","二十四节气","奇门九星","四象"
]

function _leapMonth(y) { return _lunarInfo[y - 1900] & 0xf }
function _leapDays(y) {
    if (_leapMonth(y))
        return (_lunarInfo[y - 1900] & 0x10000) ? 30 : 29
    return 0
}
function _monthDays(y, m) {
    return (_lunarInfo[y - 1900] & (0x10000 >> m)) ? 30 : 29
}
function _yearDays(y) {
    var sum = 348
    for (var i = 0x8000; i > 0x8; i >>= 1)
        sum += (_lunarInfo[y - 1900] & i) ? 1 : 0
    return sum + _leapDays(y)
}

function lunarOf(date) {
    var offset = Math.floor((Date.UTC(date.getFullYear(), date.getMonth(), date.getDate())
        - Date.UTC(1900, 0, 31)) / 86400000)
    var i, leap = 0, temp = 0
    for (i = 1900; i <= _lunarEndYear && offset > 0; i++) {
        temp = _yearDays(i)
        offset -= temp
    }
    if (offset < 0) {
        offset += temp
        i--
    }
    var year = i
    leap = _leapMonth(i)
    var isLeap = false
    for (i = 1; i < 13 && offset > 0; i++) {
        if (leap > 0 && i === (leap + 1) && !isLeap) {
            --i
            isLeap = true
            temp = _leapDays(year)
        } else {
            temp = _monthDays(year, i)
        }
        if (isLeap && i === (leap + 1))
            isLeap = false
        offset -= temp
    }
    if (offset === 0 && leap > 0 && i === leap + 1) {
        if (isLeap)
            isLeap = false
        else {
            isLeap = true
            --i
        }
    }
    if (offset < 0) {
        offset += temp
        --i
    }
    return {
        year: year,
        text: "农历" + (isLeap ? "闰" : "") + _yueMing[i - 1] + "月" + _riMing[offset]
    }
}

function ganZhiYearOf(date) {
    var y = date.getFullYear()
    var terms = _termsOfYear(y)
    var lichun = terms[2]
    var before = (date.getMonth() + 1 < lichun.month)
        || (date.getMonth() + 1 === lichun.month && date.getDate() < lichun.day)
    if (before)
        y -= 1
    return _tianGan[(y - 4) % 10] + _diZhi[(y - 4) % 12] + "年"
}

function shiKeOf(date) {
    var sc = shiChenOf(date)
    var start = (sc.index * 2 + 23) % 24
    var mins = date.getHours() * 60 + date.getMinutes()
    var startMins = start * 60
    if (mins < startMins)
        mins += 24 * 60
    var ke = Math.floor((mins - startMins) / 15)
    if (ke < 0) ke = 0
    if (ke > 7) ke = 7
    return { shichen: sc.name, ke: ke, text: sc.name + "时" + _keMing[ke] }
}

function _termsOfYear(y) {
    var c = _jieqiC20
    var yy = y % 100
    if (y >= 2100 && y <= 2199) {
        c = _jieqiC21
        yy = y - 2100
    } else if (y >= 1900 && y <= 1999) {
        c = _jieqiC19
        yy = y % 100
    } else if (y >= 2200) {
        c = _jieqiC21
        yy = y - 2100
    }
    var list = []
    for (var i = 0; i < 24; i++) {
        var day = Math.floor(yy * 0.2422 + c[i]) - Math.floor(yy / 4)
        list.push({ year: y, month: _jieqiMonth[i], day: day, name: _jieqiNames[i] })
    }
    return list
}

function solarTermOf(date) {
    var y = date.getFullYear()
    var stamp = y * 10000 + (date.getMonth() + 1) * 100 + date.getDate()
    var terms = _termsOfYear(y - 1).concat(_termsOfYear(y)).concat(_termsOfYear(y + 1))
    var best = 0
    for (var i = 0; i < terms.length; i++) {
        var ts = terms[i].year * 10000 + terms[i].month * 100 + terms[i].day
        if (ts <= stamp)
            best = i
    }
    var cur = terms[best]
    var idx = 0
    for (var j = 0; j < 24; j++) {
        if (_jieqiNames[j] === cur.name) {
            idx = j
            break
        }
    }
    var isToday = cur.year === y && cur.month === (date.getMonth() + 1) && cur.day === date.getDate()
    return {
        name: cur.name,
        index: idx,
        isToday: isToday,
        text: isToday ? ("今日" + cur.name) : cur.name
    }
}

function shiChenOf(date) {
    var idx = Math.floor(((date.getHours() + 1) % 24) / 2)
    return { index: idx, name: _shiChen[idx] }
}

function guaOf(date) {
    var sc = shiChenOf(date)
    var g = _guasHoutian[_scToHoutian[sc.index]]
    return {
        index: _scToHoutian[sc.index],
        name: g.name,
        element: g.element,
        tip: g.tip,
        shichen: sc.name,
        title: g.name + g.element,
        line: sc.name + "时" + g.name + "卦"
    }
}

function _findGuaIndex(list, name) {
    for (var i = 0; i < list.length; i++) {
        if (list[i].name === name)
            return i
    }
    return 0
}

function wuXingOf(date) {
    var m = date.getMonth() + 1
    if (m === 3 || m === 4) return 0
    if (m === 5 || m === 6) return 1
    if (m === 7 || m === 8 || m === 9) return 2
    if (m === 10 || m === 11) return 3
    return 4
}

function shengXiaoYearOf(date) {
    var y = date.getFullYear()
    var terms = _termsOfYear(y)
    var lichun = terms[2]
    var before = (date.getMonth() + 1 < lichun.month)
        || (date.getMonth() + 1 === lichun.month && date.getDate() < lichun.day)
    if (before)
        y -= 1
    return (y - 4) % 12
}

function themeName(id) {
    if (id < 0 || id >= THEME_COUNT)
        return ""
    return _themeNames[id]
}


function themeRotates(id) {
    return id !== THEME_CLOCK
}

var _shiChenAlias = ["夜半","鸡鸣","平旦","日出","食时","隅中","日中","日昳","晡时","日入","黄昏","人定"]

function shiChenRangeOf(date) {
    var sc = shiChenOf(date)
    return sc.name + "时" + _shiChenAlias[sc.index]
}

function nextTermOf(date) {
    var y = date.getFullYear()
    var stamp = y * 10000 + (date.getMonth() + 1) * 100 + date.getDate()
    var terms = _termsOfYear(y).concat(_termsOfYear(y + 1))
    for (var i = 0; i < terms.length; i++) {
        var ts = terms[i].year * 10000 + terms[i].month * 100 + terms[i].day
        if (ts > stamp)
            return terms[i]
    }
    return terms[0]
}

function daysUntilTerm(date, term) {
    var a = Date.UTC(date.getFullYear(), date.getMonth(), date.getDate())
    var b = Date.UTC(term.year, term.month - 1, term.day)
    return Math.round((b - a) / 86400000)
}

function wuXingShengOf(idx) {
    return _wuXing[idx].name + "生" + _wuXing[(idx + 1) % 5].name
}

function wuXingKeOf(idx) {
    return _wuXing[idx].name + "克" + _wuXing[(idx + 2) % 5].name
}

function xiantianNumOf(name) {
    var map = { "乾": 1, "兑": 2, "离": 3, "震": 4, "巽": 5, "坎": 6, "艮": 7, "坤": 8 }
    return map[name] || 1
}

function heTuPhraseOf(idx) {
    var phrases = [
        "天三生木 地八成之",
        "地二生火 天七成之",
        "天五生土 地十成之",
        "地四生金 天九成之",
        "天一生水 地六成之"
    ]
    return phrases[idx] || phrases[4]
}

function heTuPairOf(idx) {
    var pairs = [
        ["天三生木", "地八成之"],
        ["地二生火", "天七成之"],
        ["天五生土", "地十成之"],
        ["地四生金", "天九成之"],
        ["天一生水", "地六成之"]
    ]
    var p = pairs[idx] || pairs[4]
    return p[0] + "  ·  " + p[1]
}

function cnNumOf(n) {
    var dig = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
    n = Math.floor(Number(n))
    if (n < 0)
        return String(n)
    if (n <= 10)
        return ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"][n]
    if (n < 20)
        return "十" + dig[n - 10]
    if (n < 100) {
        var t = Math.floor(n / 10)
        var o = n % 10
        return dig[t] + "十" + (o ? dig[o] : "")
    }
    return String(n)
}

function yinYangOf(date) {
    return shiChenOf(date).index < 6 ? "阳" : "阴"
}

function lunarShortOf(date) {
    return lunarOf(date).text.replace("农历", "")
}

function themeActive(id, date) {
    var sc = shiChenOf(date)
    var g = guaOf(date)
    switch (id) {
    case THEME_HOUTIAN: return g.index
    case THEME_XIANTIAN: return _findGuaIndex(_guasXiantian, g.name)
    case THEME_HELO: return [1, 0, 3, 6, 7, 8, 5, 2][g.index]
    case THEME_SHICHEN: return sc.index
    case THEME_JIEQI: return solarTermOf(date).index
    case THEME_QIMEN: return g.index
    case THEME_SIXIANG: return Math.floor(sc.index / 3) % 4
    default: return 0
    }
}

function themeHeadline(id, date) {
    var term = solarTermOf(date)
    var sc = shiChenOf(date)
    var g = guaOf(date)
    var wx = wuXingOf(date)
    var cell, star, xg, jl, sx
    switch (id) {
    case THEME_HOUTIAN:
        return g.name + g.element + "  ·  " + g.tip
    case THEME_XIANTIAN:
        xg = _guasXiantian[themeActive(id, date)]
        return xg.name + "卦  ·  " + xg.tip
    case THEME_HELO:
        cell = _luoShu[themeActive(THEME_HELO, date)]
        return _ziBai[cell.n - 1] + cell.name + "  ·  " + _wuXing[wx].name + "旺"
    case THEME_SHICHEN:
        jl = _jingLuo[sc.index]
        return sc.name + _shengXiao[sc.index] + "  ·  " + jl.tip + jl.name
    case THEME_JIEQI:
        return "第" + cnNumOf(term.index + 1) + "节气  ·  " + term.name
    case THEME_QIMEN:
        star = _qiMen[themeActive(THEME_QIMEN, date)]
        return star.name + "值符  ·  " + star.tip
    case THEME_SIXIANG:
        sx = _siXiang[themeActive(id, date)]
        return sx.name + "值守  ·  " + sx.tip
    default:
        return ""
    }
}

function themeSubline(id, date) {
    var sc = shiChenOf(date)
    var wx = wuXingOf(date)
    var term = solarTermOf(date)
    var sx = shengXiaoYearOf(date)
    var nxt, xg, yy
    yy = yinYangOf(date)
    switch (id) {
    case THEME_CLOCK:
        return ""
    case THEME_HOUTIAN:
        return (yy === "阳" ? "动而生阳" : "静而生阴") + "  ·  " + lunarShortOf(date)
    case THEME_XIANTIAN:
        xg = _guasXiantian[themeActive(id, date)]
        return "先天数" + cnNumOf(xiantianNumOf(xg.name)) + "  ·  " + lunarShortOf(date)
    case THEME_HELO:
        return heTuPairOf(wx)
    case THEME_SHICHEN:
        return ganZhiYearOf(date) + "属" + _shengXiao[sx] + "  ·  " + _shiChenAlias[sc.index]
    case THEME_JIEQI:
        nxt = nextTermOf(date)
        if (term.isToday)
            return "交节之日  ·  " + lunarShortOf(date)
        return "距" + nxt.name + "尚余  ·  " + cnNumOf(daysUntilTerm(date, nxt)) + "日"
    case THEME_QIMEN:
        return "天盘值事  ·  " + lunarShortOf(date)
    case THEME_SIXIANG:
        return (yy === "阳" ? "阳仪主事" : "阴仪主事") + "  ·  " + lunarShortOf(date)
    default:
        return ganZhiYearOf(date) + "  ·  " + lunarShortOf(date)
    }
}

function themeTimeLine(id, date) {
    var sc = shiChenOf(date)
    var sk = shiKeOf(date)
    var yy = yinYangOf(date)
    switch (id) {
    case THEME_HOUTIAN:
        return sk.text
    case THEME_XIANTIAN:
        return "天地定位"
    case THEME_HELO:
        return sk.text
    case THEME_SHICHEN:
        return sk.text
    case THEME_JIEQI:
        return _shiChenAlias[sc.index]
    case THEME_QIMEN:
        return yy === "阳" ? "阳升" : "阴长"
    case THEME_SIXIANG:
        return sk.text
    default:
        return ""
    }
}

function baguaHeadline(date) { return themeHeadline(THEME_HOUTIAN, date) }
function baguaSubline(date) { return themeSubline(THEME_HOUTIAN, date) }
function baguaTimeLine(date) { return themeTimeLine(THEME_HOUTIAN, date) }

function dialGuasHoutian() { return _guasHoutian }
function dialGuasXiantian() { return _guasXiantian }
function dialJingLuo() { return _jingLuo }
function dialWuXing() { return _wuXing }
function dialQiMen() { return _qiMen }
function dialSiXiang() { return _siXiang }
function dialLuoShu() { return _luoShu }
function dialJieqi() { return _jieqiNames }
function dialDiZhi() { return _diZhi }
function dialShengXiao() { return _shengXiao }
function dialZiBai() { return _ziBai }
function dialShiChen() {
    var out = []
    for (var i = 0; i < 12; ++i)
        out.push({ name: _diZhi[i], sub: _shengXiao[i] })
    return out
}
function dialWxName(date) { return _wuXing[wuXingOf(date)].name }
function dialJingName(date) { return _jingLuo[shiChenOf(date).index].name }
