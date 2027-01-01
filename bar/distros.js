.pragma library
// Дистрибутивы: id из /etc/os-release, значок Nerd Font, имя. Значок в баре и логотип в окне системы.
// Нет своего значка — берётся родитель (ID_LIKE), нет и его — пингвин.
var list = [
    ["arch", 0xF303, "Arch"], ["cachyos", 0xF385, "CachyOS"], ["endeavouros", 0xF322, "EndeavourOS"], ["manjaro", 0xF312, "Manjaro"],
    ["garuda", 0xF337, "Garuda"], ["artix", 0xF31F, "Artix"], ["arcolinux", 0xF346, "ArcoLinux"], ["archcraft", 0xF345, "Archcraft"],
    ["xerolinux", 0xF34A, "XeroLinux"], ["parabola", 0xF340, "Parabola"],
    ["debian", 0xF306, "Debian"], ["ubuntu", 0xF31B, "Ubuntu"], ["linuxmint", 0xF30E, "Mint"], ["pop", 0xF32A, "Pop!_OS"],
    ["zorin", 0xF32F, "Zorin"], ["elementary", 0xF309, "elementary"], ["neon", 0xF331, "KDE neon"], ["deepin", 0xF321, "deepin"],
    ["kali", 0xF327, "Kali"], ["parrot", 0xF329, "Parrot"], ["devuan", 0xF307, "Devuan"], ["mx", 0xF33F, "MX"],
    ["raspbian", 0xF315, "Raspberry Pi"], ["vanilla", 0xF366, "Vanilla"],
    ["fedora", 0xF30A, "Fedora"], ["nobara", 0xF380, "Nobara"], ["rhel", 0xF316, "Red Hat"], ["centos", 0xF304, "CentOS"],
    ["rocky", 0xF32B, "Rocky"], ["almalinux", 0xF31D, "Alma"], ["qubes", 0xF342, "Qubes"],
    ["opensuse", 0xF314, "openSUSE"], ["opensuse-tumbleweed", 0xF37D, "Tumbleweed"], ["opensuse-leap", 0xF37E, "Leap"],
    ["nixos", 0xF313, "NixOS"], ["guix", 0xF325, "Guix"], ["gentoo", 0xF30D, "Gentoo"], ["void", 0xF32E, "Void"],
    ["alpine", 0xF300, "Alpine"], ["postmarketos", 0xF374, "postmarketOS"], ["slackware", 0xF318, "Slackware"],
    ["solus", 0xF32D, "Solus"], ["mageia", 0xF310, "Mageia"], ["freebsd", 0xF30C, "FreeBSD"],
    ["hyprland", 0xF359, "Hyprland"], ["linux", 0xF31A, "Linux"]
];
function find(id) { return list.find(d => d[0] === id) || null; }
// текст /etc/os-release -> { id, glyph, name }; want — выбор из настроек ("auto" — как есть)
function pick(text, want) {
    const v = {};
    for (const l of String(text || "").split("\n")) {
        const m = l.match(/^([A-Z_]+)=["']?(.*?)["']?\s*$/);
        if (m) v[m[1]] = m[2];
    }
    const own = find((v.ID || "").toLowerCase());
    let d = want && want !== "auto" ? find(want) : null;
    if (!d) d = own;
    if (!d) for (const k of (v.ID_LIKE || "").toLowerCase().split(/\s+/)) if ((d = find(k))) break;
    if (!d) d = find("linux");
    // имя — того, что стоит на самом деле; незнакомый дистрибутив подписан своим именем
    return { id: d[0], glyph: String.fromCodePoint(d[1]), name: own ? own[2] : (v.NAME || "Linux").replace(/\s*(GNU\/)?Linux$/i, "") || "Linux" };
}
