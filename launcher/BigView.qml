import QtQuick
import Quickshell
import "../common"
import "answers.js" as Ans

// Лаунчер в стиле big (Settings > Apps > launcher > style): сверху на белой плашке крупно то, что выбрано, под ней остальное
// в две колонки; у ответов (перевод, статья, программа) слева подробности, справа остальные строки.
// Выбранное стрелками улетает на плашку, а то, что на ней было, встаёт в список на его место — сдвигается одна строка
Item {
    id: v
    property var app: null               // ModLauncher
    property var win: null
    readonly property int headH: 44
    readonly property int plateH: 148
    readonly property int baseBody: 204  // высота под плашкой, пока подробности в неё влезают
    readonly property int footH: 40
    readonly property color fg: Theme.ink("#e6e6e6")
    readonly property var cur: {         // что на плашке: у раскрытых по Shift действий — их строка
        const r = app.results[app.sel];
        return r && (r.kind === "x" || r.kind === "appact") ? app.results[app.onPlate] || r : r || null;
    }
    readonly property var sp: spec(cur)
    readonly property bool split: !!sp.body
    readonly property bool toy: app.toyShown
    readonly property real toyW: toy ? 268 : 0
    property real toyA: toyW
    Behavior on toyA { enabled: v.app.roll >= 1; NumberAnimation { duration: Fx.ms(220); easing.type: Easing.OutCubic } }
    readonly property int lw: Math.round(width - toyA)
    readonly property int bodyW: !split ? 0 : app.results.length > 1 ? Math.round(lw * 2 / 3) : lw
    // остальных строк мало — окно ниже, пустого места не остаётся: до двух — одна колонка, дальше поровну в две
    readonly property int rest: Math.max(0, app.results.length - 1)
    readonly property int rowsN: rest <= 2 ? rest : Math.min(6, Math.ceil(rest / 2))
    readonly property int rowH: 34
    readonly property real bodyNeed: split ? bd.implicitHeight : rowsN * rowH
    property real bodyWant: bodyNeed     // растёт сразу, сжимается, когда перестали печатать — иначе прыгает на каждой букве
    onBodyNeedChanged: if (bodyNeed >= bodyWant || app.roll < 1) { shrink.stop(); bodyWant = bodyNeed; } else shrink.restart();
    Timer { id: shrink; interval: 200; onTriggered: v.bodyWant = v.bodyNeed }
    readonly property real bodyH: height - headH - plateH - footH
    readonly property int sideH: 29
    readonly property int slotsN: split ? Math.max(4, Math.floor((Math.min(bodyWant, baseBody + app.bigExtra) - 28) / sideH)) : 12
    Binding { target: v.app; property: "bigSlots"; value: v.slotsN }
    Binding { target: v.app; property: "bigStep"; value: v.split ? v.slotsN : Math.max(1, v.rowsN) }
    readonly property var slots: {
        const out = [], n = app.results.length;
        for (let i = app.top; i < n && out.length < slotsN; i++) if (i !== app.onPlate) out.push(i);
        return out;
    }
    function lineAt(y) { return Math.max(0, Math.floor(y / win.lh)); }

    // ---- что и как показать про строку ----
    function name(r) { return !r ? "" : r.kind === "app" ? r.e.name : String(r.label || ""); }
    function used(e) {
        const n = app.usageView[e.id] || 0, t = ((app.usageView._t || {})[e.id]) || 0, w = app.findWindow(e);
        const last = t ? app.ago(t) : "";
        if (w) return "open on workspace " + w.workspace.name + (last ? ", " + last : "");
        return n ? "opened " + n + (n === 1 ? " time" : " times") + (last ? ", last one " + last : "") : "";
    }
    function cardOf(r) { return app.cardCache[String(r.kind === "web" ? r.label : app.ansQ).toLowerCase()] || null; }
    function pic(w) { return w && w.imgs && w.imgs.length ? { pic: "file://" + w.imgs[0].p, shot: w.imgs[0] } : {}; }
    function spec(r) {
        if (!r) return { key: "none", title: "nothing found", pale: true, act: "" };
        const a = app, s = { key: r.kind + ":" + name(r), title: name(r), at: r.at, len: r.len, red: !!r.red, act: "open", sub: r.desc || "" };
        const put = o => Object.assign(s, o), eq = () => s.title.replace(/^= /, "").split(" = ");
        switch (r.kind) {
        case "app": {
            const w = a.findWindow(r.e);
            return put({ icon: r.e.icon ? Quickshell.iconPath(r.e.icon, true) : "", glyph: name(r)[0], sub: r.e.genericName || r.e.comment || "", right: used(r.e),
                         hint: w ? "enter goes there, shift enter opens one more" : "", act: w ? "go there" : "open" });
        }
        case "hint": return put({ pale: true, act: "" });
        case "wait": return put({ pre: "", sub: "looking it up", hint: "", act: "search google", body: "wait", d: { busy: "searching" } });
        case "dict": {
            const d = a.dictRes.d, ps = Ans.poses(d).join(", "), ip = Ans.ipa(d), b = Ans.more(a.ansQ, d, a.ansCard);
            return put({ title: r.copy, pre: a.ansQ, at: -1, max: 128, sub: [ip && r.desc.slice(0, 2) !== "ru" ? "/" + ip + "/" : "", ps, r.desc].filter(x => x).join("   "), act: "copy", body: b ? "dict" : "", d: d });         // кроме перевода ничего нет — под плашкой просто остальные строки
        }
        case "mean": return put({ title: a.ansQ, at: -1, sub: Ans.poses(a.dictRes.d).join(", "), act: "copy", body: "mean", d: a.dictRes.d, glyph: "", right: "meaning" });
        case "wiki": { const c = cardOf(r); return c && c.wiki ? put(Object.assign({ title: c.wiki.title, sub: c.wiki.desc || "wikipedia", act: "read", body: "article", d: c }, pic(c.wiki))) : put({}); }
        case "pkg": { const c = cardOf(r); return c ? put({ icon: c.flat && c.flat.iconPic ? "file://" + c.flat.iconPic.p : "", glyph: String.fromCodePoint(0xF03D6), nerd: true, title: c.flat ? c.flat.name : c.pkg.name,
                            sub: r.desc, act: c.pkg && !c.pkg.installed ? "install" : "look up", body: "pkg", d: c }) : put({}); }
        case "web": {
            const c = cardOf(r), o = { act: "search google", sub: r.desc && r.desc !== "google" ? r.desc : "search google" };
            if (c && Ans.fits(r.label, c.wiki)) return put(Object.assign(o, { sub: c.wiki.desc || o.sub, body: "article", d: c }, pic(c.wiki)));
            if (c && (c.flat || c.pkg)) return put(Object.assign(o, { icon: c.flat && c.flat.iconPic ? "file://" + c.flat.iconPic.p : "", body: "pkg", d: c }));
            if (c && c.failed) return put(Object.assign(o, { sub: "no connection, enter opens google in the browser" }));
            if (Settings.launcher("wiki") === false || c && (c.done || c.wiki)) return put(o);
            return put(Object.assign(o, { body: "wait", d: { busy: "searching" } }));
        }
        case "calc": { const u = s.title.match(/^= (.+?) ([a-zа-яё°\/]+)$/i); return put({ pre: u ? r.desc.split(" -> ")[0] : a.query.trim().replace(/^=/, ""), title: u ? u[1] : eq()[0], unit: u ? u[2] : "", max: 192, sub: r.desc === "calculator" || u ? "" : r.desc, act: "copy" }); }
        case "fx": { const p = s.title.split(" = "), q = (p[1] || "").match(/^(.*) ([A-Z]{3})$/); return put({ pre: p[1] ? p[0].toLowerCase() : "", title: q ? q[1] : s.title, unit: q ? q[2].toLowerCase() : "", max: 192, act: r.copy ? "copy" : "" }); }
        case "tz": { const p = s.title.split("   "); return put({ pre: p[0], title: p[1] || "", max: 192, act: "copy" }); }
        case "timer": return put({ pre: r.tlabel || "timer", title: a.fmtDur(r.secs), max: 192, sub: "", act: "start" });
        case "timerStop": { const p = s.title.split("   of "); return put({ pre: "running", title: p[0], sub: p[1] ? "of " + p[1] : "", max: 192, act: "cancel" }); }
        case "color": return put({ sw: r.col.sw, dark: 0.299 * r.col.sw.r + 0.587 * r.col.sw.g + 0.114 * r.col.sw.b < 0.5, pre: "", sub: r.col.vals.filter(x => x !== r.label).join("    "), right: "lightness " + Math.round(r.col.l * 100) + "%", act: "copy" });
        case "media": {
            const p = a.mediaPlayer, t = p ? p.trackTitle || "unknown track" : "";
            return put({ key: "media:" + r.op + t, title: t, pre: p && p.trackArtist ? p.trackArtist : "", pic: p && p.trackArtUrl ? p.trackArtUrl : "", wide: 0.24, align: 0.5, sub: r.op === "toggle" ? r.desc : r.label, act: r.op === "toggle" ? (p && p.isPlaying ? "pause" : "play") : r.op });
        }
        case "clip": {
            const t = a.previewKey === r.line ? a.previewText : "";
            if (r.sign === "#") return put({ key: "clip:" + r.line, title: "picture", pic: a.previewKey === r.line ? a.previewImg : "", wide: 0.36, align: 0.5, sub: r.info ? [r.info.dims.replace("x", " x "), r.info.fmt.toLowerCase(), r.info.size].filter(x => x).join(", ") : "", act: "paste" });
            const many = t.trim().indexOf("\n") >= 0 || t.length > 120;
            return put({ key: "clip:" + r.line, title: many ? "" : s.title, text: many ? t.replace(/\s+$/, "") : "", sub: many ? "" : t ? t.length + " characters" : "", act: "paste", at: -1 });
        }
        case "sym": return put({ glyph: r.sign, nerd: !!r.nerd, sym: true, sub: "U+" + r.sign.codePointAt(0).toString(16).toUpperCase() + "   " + r.desc, act: "paste" });
        case "cmd": return put({ pre: "run in a terminal", sub: "", act: "run" });
        case "kill": return put({ pre: "end the process", title: s.title.slice(5), act: "end" });
        case "file": {
            const im = !r.dir && a.isImg(r.full), pv = a.previewKey === r.full;
            return put({ key: "file:" + r.full, pic: im && pv ? a.previewImg : "", wide: 0.36, align: 0.4, text: !im && pv ? a.previewText : "" });
        }
        case "guide": { const g = a.guide.find(x => s.title === x.ex.padEnd(10) + x.what) || { ex: "", what: s.title }; return put({ glyph: g.ex, title: g.what, sub: g.say || "", act: g.fill ? "try it" : "" }); }
        case "update": return put({ title: "Glyph", glyph: "^", sub: "a new version", right: r.desc, act: "update and restart", body: "log", d: { log: a.upd.log || [], n: a.upd.behind, note: a.upd.dirty ? "Local changes in the shell folder may block it." : "" } });
        case "updated": return put({ title: "What's new", glyph: "*", sub: "glyph was updated", right: r.desc, act: "got it", body: "log", d: { log: (a.updDone || {}).log || [], n: ((a.updDone || {}).log || []).length } });
        case "updCheck": return put({ act: "check again" });
        case "deps": { const m = a.deps.missing || []; return put({ title: m.length ? m.length + (m.length === 1 ? " package is missing" : " packages are missing") : "All packages are installed", sub: m.length ? "" : r.desc, act: m.length ? "copy the command" : "", body: m.length ? "deps" : "", d: { rows: m.map(x => [x.pkg, x.what]), cmd: a.deps.cmd } }); }
        case "binds": { const m = a.binds.missing || []; return put({ title: m.length ? m.length + (m.length === 1 ? " key is not bound" : " keys are not bound") : "All keys are bound", sub: m.length ? "" : r.desc, act: m.length ? "copy the lines" : "", body: m.length ? "deps" : "", d: { rows: m.map(x => [x.keys, x.what]), cmd: a.binds.lines } }); }
        }
        return s;
    }

    // ---- рисуем ----
    component Line: Rectangle { height: 1; color: v.fg; opacity: 0.35 * Math.min(1, v.app.intro * 1.5) }
    BigText {   // справа в строке поиска: что показано
        anchors.right: parent.right; anchors.rightMargin: 20 + v.toyA; y: Math.round(v.headH / 2 - height / 2)
        readonly property var an: v.app.ansRows
        visible: v.width - v.toyA - implicitWidth - 40 > v.app.headW
        o: 0.45
        text: v.app.scramble(v.app.query === "" ? v.app.apps.length + " apps" : an.length > 1 && v.app.sel < an.length
              ? [an[v.app.sel].desc.replace(/^\w\w > \w\w$/, "translation")].concat(["tab: " + an.filter((x, i) => i !== v.app.sel).map(x => x.desc.replace(/^\w\w > \w\w$/, "translation")).join(", ")]).join(", ")
              : v.app.results.length + (v.app.results.length === 1 ? " result" : " results"), v.app.reveal)
    }
    BigPlate { id: plate; app: v.app; win: v.win; sp: v.sp; y: v.headH; width: v.lw; height: v.plateH; line: v.lineAt(v.headH) }

    BigBody {   // подробности
        id: bd
        y: v.headH + v.plateH; width: v.bodyW; height: v.bodyH; clip: true
        visible: v.split; app: v.app; minH: v.baseBody
        kind: v.sp.body || ""; d: v.sp.d || ({})
        opacity: v.app.rowP(v.lineAt(y) + 3)
    }
    Line { visible: v.split; x: v.bodyW; y: v.headH + v.plateH; width: 1; height: v.bodyH }
    Item {   // остальные строки: две колонки или одна справа от подробностей
        id: side
        x: v.split ? v.bodyW + 1 : 0; y: v.headH + v.plateH
        width: v.lw - x; height: v.bodyH; clip: true
        readonly property int cols: v.split || v.rest <= 2 ? 1 : 2
        readonly property int rh: v.split ? v.sideH : v.rowH
        Item {
            visible: v.split; width: parent.width; height: 26
            readonly property var first: v.slots.length ? v.app.results[v.slots[0]] : null
            BigText { id: cap; x: 14; y: 8; o: 0.45; text: v.app.scramble(!parent.first ? "" : parent.first.kind === "web" ? "google" : v.app.ansRows.indexOf(parent.first) >= 0 ? "more answers" : "apps", v.app.rowP(v.lineAt(side.y))) }
            Line { visible: cap.text !== ""; x: cap.x + cap.implicitWidth + 10; y: 15; width: parent.width - x - 16 }
        }
        Repeater {
            model: v.slotsN
            BigRow {
                required property int index
                app: v.app
                i: index < v.slots.length ? v.slots[index] : -1
                num: !v.split
                screenW: v.win ? v.win.width : 2560
                readonly property bool second: side.cols === 2 && index >= v.rowsN
                x: second ? Math.ceil(side.width / 2) : 0
                y: v.split ? 26 + index * side.rh : (second ? index - v.rowsN : index) * side.rh
                width: side.cols === 2 ? Math.floor(side.width / 2) : side.width; height: side.rh
                line: v.lineAt(side.y + y)
            }
        }
        Line { visible: side.cols === 2; x: Math.floor(side.width / 2); width: 1; height: v.rowsN * v.rowH }
    }

    // ---- бонсай / корова: своя колонка справа во всю высоту ----
    Item {
        id: toyBox
        visible: v.toyA > 1
        x: v.lw; y: v.headH; width: 268; height: v.height - v.headH - v.footH; clip: true
        Line { width: 1; height: parent.height }
        Binding { target: v.app; property: "toyCols"; value: 38 }
        Binding { target: v.app; property: "toyRows"; value: 22 }
        BigText {
            id: tree
            anchors.bottom: parent.bottom; anchors.bottomMargin: v.app.toyKind === "bonsai" ? 0 : 8
            anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: 1
            lineHeightMode: Text.FixedHeight; lineHeight: 15
            textFormat: v.app.toyKind === "bonsai" ? Text.StyledText : Text.PlainText
            text: !v.toy ? "" : v.app.toyKind === "bonsai" ? v.app.toyHtml() : v.app.toyCow
            opacity: v.app.rowP(v.lineAt(200))
        }
        BigText { visible: v.app.toyKind === "bonsai"; x: 14; y: 10; o: 0.45 * v.app.reveal; text: "bonsai, " + v.app.bonsaiAgeText() }
    }

    Line { y: v.headH - 1; width: v.width; visible: v.toyA > 1 }

    // ---- низ: режим, клавиши, место в списке ----
    Item {
        id: foot
        y: v.height - v.footH; width: v.width; height: v.footH
        readonly property real p: v.app.revealEnd
        component Chip: Rectangle { property string t: ""; width: ct.implicitWidth + 16; height: 23; color: v.fg; opacity: Math.min(1, foot.p * 1.5); BigText { id: ct; anchors.centerIn: parent; text: v.app.scramble(parent.t, foot.p); color: "#000000" } }
        Line { width: parent.width }
        Chip { id: mode; x: 20; anchors.verticalCenter: parent.verticalCenter; t: v.app.modeName.toUpperCase() }
        Row {
            anchors.verticalCenter: parent.verticalCenter; x: mode.x + mode.width + 16; spacing: 18
            Repeater {
                model: [["enter", v.sp.act || ""], ["tab", v.app.ansRows.length > 1 ? "next answer" : ""], ["↑↓", v.app.results.length > 1 ? "move" : ""],
                        ["shift", v.cur && v.app.extrasFor(v.cur).length ? "more" : ""], ["del", v.cur && v.cur.kind === "clip" ? "delete" : ""],
                        ["/", v.app.mode !== "help" ? "help" : ""], ["esc", v.app.query ? "clear" : "close"]].filter(k => k[1])
                Row {
                    id: kr
                    required property var modelData
                    spacing: 7
                    BigText { text: v.app.scramble(kr.modelData[0], foot.p) }
                    BigText { text: v.app.scramble(kr.modelData[1], foot.p); o: 0.45 }
                }
            }
        }
        BigText { anchors.right: pos.left; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; o: 0.45
                  text: v.app.scramble(v.app.mode ? "" : v.app.query === "" ? "most used first" : v.app.appHit ? "best match" : "", foot.p) }
        Chip { id: pos; anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; t: v.app.results.length ? (v.app.sel + 1) + "/" + v.app.results.length : "0/0" }
    }
}
