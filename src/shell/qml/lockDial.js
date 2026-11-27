.pragma library

var THEME_HOUTIAN = 1
var THEME_XIANTIAN = 2
var THEME_HELO = 3
var THEME_SHICHEN = 4
var THEME_JIEQI = 5
var THEME_QIMEN = 6
var THEME_SIXIANG = 7

function paintFace(ctx, cx, cy, r) {
    ctx.beginPath()
    ctx.arc(cx, cy, r, 0, Math.PI * 2)
    ctx.fillStyle = "#12FFFFFF"
    ctx.fill()
    ctx.lineWidth = 1.2
    ctx.strokeStyle = "#55FFFFFF"
    ctx.stroke()
    ctx.beginPath()
    ctx.arc(cx, cy, r - 10, 0, Math.PI * 2)
    ctx.strokeStyle = "#22FFFFFF"
    ctx.lineWidth = 1
    ctx.stroke()
}

function paintHighlight(ctx, cx, cy, r, count, active) {
    if (count <= 0)
        return
    var a0 = (active / count) * Math.PI * 2 - Math.PI / 2 - Math.PI / count
    ctx.beginPath()
    ctx.moveTo(cx, cy)
    ctx.arc(cx, cy, r - 3, a0, a0 + Math.PI * 2 / count)
    ctx.closePath()
    ctx.fillStyle = "#24FFD60A"
    ctx.fill()
}

function paintTicks(ctx, cx, cy, r, count) {
    for (var i = 0; i < count; ++i) {
        var a = (i / count) * Math.PI * 2 - Math.PI / 2
        var c = Math.cos(a)
        var s = Math.sin(a)
        ctx.beginPath()
        ctx.moveTo(cx + c * (r - 3), cy + s * (r - 3))
        ctx.lineTo(cx + c * (r - 9), cy + s * (r - 9))
        ctx.strokeStyle = "#33FFFFFF"
        ctx.lineWidth = 1
        ctx.stroke()
    }
}

function paintTaiji(ctx, cx, cy, ty) {
    ctx.beginPath()
    ctx.arc(cx, cy, ty, 0, Math.PI * 2)
    ctx.fillStyle = "#F5F5F7"
    ctx.fill()
    ctx.beginPath()
    ctx.arc(cx, cy, ty, Math.PI / 2, Math.PI * 1.5)
    ctx.fillStyle = "#1C1C1E"
    ctx.fill()
    ctx.beginPath()
    ctx.arc(cx, cy - ty / 2, ty / 2, 0, Math.PI * 2)
    ctx.fillStyle = "#1C1C1E"
    ctx.fill()
    ctx.beginPath()
    ctx.arc(cx, cy + ty / 2, ty / 2, 0, Math.PI * 2)
    ctx.fillStyle = "#F5F5F7"
    ctx.fill()
    ctx.beginPath()
    ctx.arc(cx, cy - ty / 2, ty / 6, 0, Math.PI * 2)
    ctx.fillStyle = "#F5F5F7"
    ctx.fill()
    ctx.beginPath()
    ctx.arc(cx, cy + ty / 2, ty / 6, 0, Math.PI * 2)
    ctx.fillStyle = "#1C1C1E"
    ctx.fill()
}

function paintCenterDisk(ctx, cx, cy, rr, fill) {
    ctx.beginPath()
    ctx.arc(cx, cy, rr, 0, Math.PI * 2)
    ctx.fillStyle = fill || "#1AFFFFFF"
    ctx.fill()
    ctx.lineWidth = 1
    ctx.strokeStyle = "#33FFFFFF"
    ctx.stroke()
}

function paintUprightText(ctx, x, y, text, font, color, angleDeg) {
    ctx.save()
    ctx.translate(x, y)
    if (angleDeg)
        ctx.rotate(-angleDeg * Math.PI / 180)
    ctx.fillStyle = color
    ctx.font = font
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    ctx.fillText(text, 0, 0)
    ctx.restore()
}

function paintUprightStack(ctx, x, y, lines, angleDeg) {
    ctx.save()
    ctx.translate(x, y)
    if (angleDeg)
        ctx.rotate(-angleDeg * Math.PI / 180)
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    var total = 0
    for (var i = 0; i < lines.length; ++i)
        total += lines[i].gap || 14
    var y0 = -total / 2 + (lines[0].gap || 14) / 2
    for (var j = 0; j < lines.length; ++j) {
        var ln = lines[j]
        ctx.fillStyle = ln.color
        ctx.font = ln.font
        ctx.fillText(ln.text, 0, y0)
        y0 += (ln.gap || 14)
    }
    ctx.restore()
}

function drawGua(ctx, cx, cy, r, g, angle, on, angleDeg) {
    var a = angle - Math.PI / 2
    var cos = Math.cos(a)
    var sin = Math.sin(a)
    var col = on ? "#FFD60A" : "#77FFFFFF"
    var stroke = on ? 3.6 : 2.8
    var lineW = r * 0.18
    var gap = 3.2
    var yinGap = 4.5
    var baseR = r - 18
    for (var i = 0; i < 3; ++i) {
        var bit = g.lines[2 - i]
        var rr = baseR - i * (stroke + gap)
        var x0 = cx + cos * rr
        var y0 = cy + sin * rr
        var px = -sin
        var py = cos
        ctx.strokeStyle = col
        ctx.lineWidth = stroke
        ctx.lineCap = "butt"
        if (bit === 1) {
            ctx.beginPath()
            ctx.moveTo(x0 - px * lineW / 2, y0 - py * lineW / 2)
            ctx.lineTo(x0 + px * lineW / 2, y0 + py * lineW / 2)
            ctx.stroke()
        } else {
            ctx.beginPath()
            ctx.moveTo(x0 - px * lineW / 2, y0 - py * lineW / 2)
            ctx.lineTo(x0 - px * yinGap / 2, y0 - py * yinGap / 2)
            ctx.stroke()
            ctx.beginPath()
            ctx.moveTo(x0 + px * yinGap / 2, y0 + py * yinGap / 2)
            ctx.lineTo(x0 + px * lineW / 2, y0 + py * lineW / 2)
            ctx.stroke()
        }
    }
    var nr = r - 52
    paintUprightText(ctx, cx + cos * nr, cy + sin * nr, g.name,
                     (on ? "600 15px" : "500 13px") + " sans-serif",
                     on ? "#FFD60A" : "#AAFFFFFF", angleDeg)
}

function paintBagua(ctx, cx, cy, r, guas, active, angleDeg) {
    paintFace(ctx, cx, cy, r)
    paintTicks(ctx, cx, cy, r, 8)
    paintHighlight(ctx, cx, cy, r, 8, active)
    paintTaiji(ctx, cx, cy, r * 0.34)
    for (var i = 0; i < 8; ++i)
        drawGua(ctx, cx, cy, r, guas[i], (i / 8) * Math.PI * 2, i === active, angleDeg)
}

function paintXiantian(ctx, cx, cy, r, guas, active, angleDeg) {
    paintFace(ctx, cx, cy, r)
    paintTicks(ctx, cx, cy, r, 8)
    paintHighlight(ctx, cx, cy, r, 8, active)
    var rr = r * 0.86
    ctx.beginPath()
    for (var i = 0; i < 8; ++i) {
        var a = (i / 8) * Math.PI * 2 - Math.PI / 2
        var x = cx + Math.cos(a) * rr
        var y = cy + Math.sin(a) * rr
        if (i === 0)
            ctx.moveTo(x, y)
        else
            ctx.lineTo(x, y)
    }
    ctx.closePath()
    ctx.fillStyle = "#10FFFFFF"
    ctx.fill()
    ctx.lineWidth = 1.4
    ctx.strokeStyle = "#66FFFFFF"
    ctx.stroke()
    ctx.beginPath()
    ctx.moveTo(cx, cy - rr)
    ctx.lineTo(cx, cy + rr)
    ctx.moveTo(cx - rr, cy)
    ctx.lineTo(cx + rr, cy)
    ctx.strokeStyle = "#1AFFFFFF"
    ctx.lineWidth = 1
    ctx.stroke()
    paintTaiji(ctx, cx, cy, r * 0.32)
    for (var j = 0; j < 8; ++j)
        drawGua(ctx, cx, cy, r, guas[j], (j / 8) * Math.PI * 2, j === active, angleDeg)
}

function paintHeLo(ctx, cx, cy, r, active, wxName, angleDeg) {
    var ring = [
        { num: "9", name: "离", idx: 1 },
        { num: "4", name: "巽", idx: 0 },
        { num: "3", name: "震", idx: 3 },
        { num: "8", name: "艮", idx: 6 },
        { num: "1", name: "坎", idx: 7 },
        { num: "6", name: "乾", idx: 8 },
        { num: "7", name: "兑", idx: 5 },
        { num: "2", name: "坤", idx: 2 }
    ]
    var ringActive = 0
    for (var i = 0; i < 8; ++i) {
        if (ring[i].idx === active)
            ringActive = i
    }
    paintFace(ctx, cx, cy, r)
    paintTicks(ctx, cx, cy, r, 8)
    paintHighlight(ctx, cx, cy, r, 8, ringActive)
    paintCenterDisk(ctx, cx, cy, r * 0.3, active === 4 ? "#33FFD60A" : "#16FFFFFF")
    paintUprightText(ctx, cx, cy, wxName || "土",
                     "700 22px sans-serif",
                     active === 4 ? "#FFD60A" : "#FFD60A", angleDeg)
    for (var j = 0; j < 8; ++j) {
        var a = (j / 8) * Math.PI * 2 - Math.PI / 2
        var on = ring[j].idx === active
        var lx = cx + Math.cos(a) * (r - 30)
        var ly = cy + Math.sin(a) * (r - 30)
        paintUprightStack(ctx, lx, ly, [
            { text: ring[j].num, font: (on ? "700 15px" : "600 13px") + " sans-serif",
              color: on ? "#FFD60A" : "#88FFFFFF", gap: 14 },
            { text: ring[j].name, font: (on ? "600 14px" : "500 12px") + " sans-serif",
              color: on ? "#FFD60A" : "#AAFFFFFF", gap: 14 }
        ], angleDeg)
    }
}

function paintShiChen(ctx, cx, cy, r, labels, active, jingName, angleDeg) {
    paintFace(ctx, cx, cy, r)
    paintTicks(ctx, cx, cy, r, 12)
    paintHighlight(ctx, cx, cy, r, 12, active)
    paintCenterDisk(ctx, cx, cy, r * 0.26, "#1AFFFFFF")
    paintUprightText(ctx, cx, cy, jingName || "",
                     "700 22px sans-serif", "#FFD60A", angleDeg)
    for (var i = 0; i < labels.length; ++i) {
        var a = (i / 12) * Math.PI * 2 - Math.PI / 2
        var on = i === active
        var lx = cx + Math.cos(a) * (r - 28)
        var ly = cy + Math.sin(a) * (r - 28)
        paintUprightStack(ctx, lx, ly, [
            { text: labels[i].name, font: (on ? "700 16px" : "600 13px") + " sans-serif",
              color: on ? "#FFD60A" : "#CCFFFFFF", gap: 14 },
            { text: labels[i].sub, font: (on ? "500 11px" : "500 10px") + " sans-serif",
              color: on ? "#FFD60A" : "#66FFFFFF", gap: 12 }
        ], angleDeg)
    }
}

function paintJieQi(ctx, cx, cy, r, labels, active, angleDeg) {
    paintFace(ctx, cx, cy, r)
    paintTicks(ctx, cx, cy, r, 24)
    paintHighlight(ctx, cx, cy, r, 24, active)
    paintCenterDisk(ctx, cx, cy, r * 0.28, "#1AFFFFFF")
    var cur = labels[active] || ""
    paintUprightText(ctx, cx, cy, cur,
                     "700 22px sans-serif", "#FFD60A", angleDeg)
    for (var i = 0; i < labels.length; ++i) {
        var a = (i / 24) * Math.PI * 2 - Math.PI / 2
        var on = i === active
        if (!on && (i % 2) === 1)
            continue
        paintUprightText(ctx,
            cx + Math.cos(a) * (r - 22),
            cy + Math.sin(a) * (r - 22),
            labels[i],
            (on ? "600 11px" : "500 9px") + " sans-serif",
            on ? "#FFD60A" : "#77FFFFFF",
            angleDeg)
    }
    for (var j = 0; j < labels.length; ++j) {
        if (j === active || (j % 2) === 0)
            continue
        var a2 = (j / 24) * Math.PI * 2 - Math.PI / 2
        var c = Math.cos(a2)
        var s = Math.sin(a2)
        ctx.beginPath()
        ctx.arc(cx + c * (r - 18), cy + s * (r - 18), 1.6, 0, Math.PI * 2)
        ctx.fillStyle = "#44FFFFFF"
        ctx.fill()
    }
}

function paintQiMen(ctx, cx, cy, r, active, stars, angleDeg) {
    var ring = stars.slice(0, 8)
    paintFace(ctx, cx, cy, r)
    paintTicks(ctx, cx, cy, r, 8)
    paintHighlight(ctx, cx, cy, r, 8, active % 8)
    paintCenterDisk(ctx, cx, cy, r * 0.28, "#28FFD60A")
    paintUprightText(ctx, cx, cy, "天禽",
                     "700 20px sans-serif", "#FFD60A", angleDeg)
    for (var i = 0; i < 8; ++i) {
        var a = (i / 8) * Math.PI * 2 - Math.PI / 2
        var on = i === (active % 8)
        var name = ring[i].name
        paintUprightText(ctx,
            cx + Math.cos(a) * (r - 30),
            cy + Math.sin(a) * (r - 30),
            name,
            (on ? "700 15px" : "500 13px") + " sans-serif",
            on ? "#FFD60A" : "#AAFFFFFF",
            angleDeg)
    }
}

function paintSiXiang(ctx, cx, cy, r, active, items, angleDeg) {
    paintFace(ctx, cx, cy, r)
    paintTicks(ctx, cx, cy, r, 4)
    paintHighlight(ctx, cx, cy, r, 4, active)
    paintTaiji(ctx, cx, cy, r * 0.3)
    for (var i = 0; i < 4; ++i) {
        var a = (i / 4) * Math.PI * 2 - Math.PI / 2
        var on = i === active
        paintUprightText(ctx,
            cx + Math.cos(a) * (r - 34),
            cy + Math.sin(a) * (r - 34),
            items[i].name,
            (on ? "700 17px" : "600 14px") + " sans-serif",
            on ? "#FFD60A" : "#CCFFFFFF",
            angleDeg)
    }
}

function paint(ctx, w, h, themeId, active, data) {
    var cx = w / 2
    var cy = h / 2
    var r = Math.min(w, h) / 2 - 4
    var angleDeg = data.angleDeg || 0
    ctx.reset()
    ctx.clearRect(0, 0, w, h)
    switch (themeId) {
    case THEME_HOUTIAN:
        paintBagua(ctx, cx, cy, r, data.guas, active, angleDeg)
        break
    case THEME_XIANTIAN:
        paintXiantian(ctx, cx, cy, r, data.guas, active, angleDeg)
        break
    case THEME_HELO:
        paintHeLo(ctx, cx, cy, r, active, data.wxName, angleDeg)
        break
    case THEME_SHICHEN:
        paintShiChen(ctx, cx, cy, r, data.shichen, active, data.jingName, angleDeg)
        break
    case THEME_JIEQI:
        paintJieQi(ctx, cx, cy, r, data.jieqi, active, angleDeg)
        break
    case THEME_QIMEN:
        paintQiMen(ctx, cx, cy, r, active, data.qimen, angleDeg)
        break
    case THEME_SIXIANG:
        paintSiXiang(ctx, cx, cy, r, active, data.sixiang, angleDeg)
        break
    }
}
