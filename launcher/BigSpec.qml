import QtQuick
import Quickshell
import "../common"
import "answers.js" as Ans

// Что показать про строку результатов крупно: имя, картинка, подробности. Общее для стилей big и card
QtObject {
    property var app: null               // ModLauncher
    function name(r) { return !r ? "" : r.kind === "app" ? r.e.name : String(r.label || ""); }
    function used(e) {
        const n = app.usageView[e.id] || 0, t = ((app.usageView._t || {})[e.id]) || 0, w = app.findWindow(e);
        const last = t ? app.ago(t) : "";
        if (w) return "open on workspace " + w.workspace.name + (last ? ", " + last : "");
        return n ? "opened " + n + (n === 1 ? " time" : " times") + (last ? ", last one " + last : "") : "";
    }
    // про выбранное парами [подпись, значение]; more — с подробностями (справа от списка в стиле big)
    function facts(r, more) {
        if (!r) return [];
        if (r.kind === "app") {
            const e = r.e, u = app.usageView, n = u[e.id] || 0, t = (u._t || {})[e.id] || 0, w = app.findWindows(e);
            const out = [["opened", n ? n + (n === 1 ? " time" : " times") : "never from here"], ["last", t ? app.ago(t) : "-"],
                         ["window", w.length > 1 ? w.length + " open" : w.length ? "workspace " + w[0].workspace.name : "not open"]];
            if (!more) return out;
            const c = (e.command || []).filter(x => !/^(env|[A-Z_]+=.*)$/.test(x)), bin = String(c[0] || "").split("/").pop();
            const k = (e.categories || []).filter(x => x && !/^(X-|Qt|KDE|GTK|GNOME|Core|ConsoleOnly)/.test(x)).slice(0, 2).map(x => x.replace(/([a-z])([A-Z])/g, "$1 $2").toLowerCase());
            return out.concat(bin ? [["command", bin]] : [], k.length ? [["kind", k.join(", ")]] : []);
        }
        // строка «то же в другом месте»: заодно напоминаем, с чего начинать запрос, чтобы попасть туда сразу
        if (more && (r.kind === "go" || r.kind === "web" && app.appHit)) return [["~", "files"], [";", "clipboard"], [":", "symbols"], [">", "command"], ["> kill", "processes"], ["?", "google"]];
        if (r.cur) { const f = r.from.toLowerCase(), c = r.cur.toLowerCase(), k = x => String(parseFloat(x.toPrecision(4))); return [["rate", "1 " + f + " = " + k(r.rate) + " " + c], ["back", "1 " + c + " = " + k(1 / r.rate) + " " + f], ["from", r.age]].concat(more ? [10, 50, 100, 500, 1000].map(x => [x + " " + f, k(x * r.rate) + " " + c]) : []); }
        if (more && (r.kind === "binds" || r.kind === "deps")) return ((spec(r).d || {}).rows || []).slice(0, 6);
        if (r.kind === "color") return r.col.vals.map(x => [x[0] === "#" ? "hex" : x.split("(")[0], x]).concat([["lightness", Math.round(r.col.l * 100) + "%"]]);
        return [];
    }
    function say(r) {
        if (!r) return "";
        if (r.kind === "app") return r.e.comment && r.e.comment !== r.e.genericName && r.e.comment !== r.e.name ? r.e.comment : "";
        if (r.kind === "update" || r.kind === "updated") return ((r.kind === "update" ? app.upd.log : (app.updDone || {}).log) || []).slice(0, 5).map(x => x.s).join("\n");
        return r.kind === "go" ? r.say : r.kind === "web" ? "Opens the search in your browser." : r.red && r.kind === "binds" ? "Enter copies the lines for the Hyprland config." : r.red ? "Enter copies the install command." : "";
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
        case "go": return put({ glyph: r.sign, nerd: true, at: -1, sub: r.desc, act: "look there" });
        case "update": return put({ title: "Glyph", glyph: "^", sub: "a new version", right: r.desc, act: "update and restart", body: "log", d: { log: a.upd.log || [], n: a.upd.behind, note: a.upd.dirty ? "Local changes in the shell folder may block it." : "" } });
        case "updated": return put({ title: "What's new", glyph: "*", sub: "glyph was updated", right: r.desc, act: "got it", body: "log", d: { log: (a.updDone || {}).log || [], n: ((a.updDone || {}).log || []).length } });
        case "updCheck": return put({ act: "check again" });
        case "deps": { const m = a.deps.missing || []; return put({ title: m.length ? m.length + (m.length === 1 ? " package is missing" : " packages are missing") : "All packages are installed", sub: m.length ? "" : r.desc, act: m.length ? "copy the command" : "", body: m.length ? "deps" : "", d: { rows: m.map(x => [x.pkg, x.what]), cmd: a.deps.cmd } }); }
        case "binds": { const m = a.binds.missing || []; return put({ title: m.length ? m.length + (m.length === 1 ? " key is not bound" : " keys are not bound") : "All keys are bound", sub: m.length ? "" : r.desc, act: m.length ? "copy the lines" : "", body: m.length ? "deps" : "", d: { rows: m.map(x => [x.keys, x.what]), cmd: a.binds.lines } }); }
        }
        return s;
    }
}
