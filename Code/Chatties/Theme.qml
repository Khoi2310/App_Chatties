pragma Singleton
import QtQuick

QtObject {
    // ── Bảng màu Discord Dark chuẩn (Ash / Onyx) + khả năng đổi màu nhấn ──
    readonly property color background:      "#313338"   // Khung chat chính
    readonly property color surface:         "#2b2d31"   // Cột kênh / thành viên
    readonly property color surfaceAlt:      "#232428"   // Thanh user dưới đáy sidebar
    readonly property color serverBar:       "#1e1f22"   // Thanh server ngoài cùng bên trái
    readonly property color floatingBg:      "#111214"   // Tooltip / menu nổi / modal tối
    readonly property color cardBg:          "#1e1f22"   // Card trong cài đặt / hồ sơ
    readonly property color inputBg:         "#383a40"   // Ô nhập tin nhắn
    readonly property color fieldBg:         "#1e1f22"   // Ô nhập form (Auth / Settings)
    readonly property color hoverBg:         "#35373c"   // Hover kênh / thành viên
    readonly property color msgHoverBg:      "#2e3035"   // Hover dòng tin nhắn
    readonly property color activeBg:        "#404249"   // Kênh đang chọn
    readonly property color divider:         "#3f4147"   // Đường kẻ phân cách
    readonly property color mentionBg:       "#2f2c28"   // Nền dòng tin nhắn có @mention mình
    readonly property color mentionBar:      "#f0b232"   // Viền trái dòng @mention

    property color accent:                   "#5865f2"   // Discord Blurple (có thể đổi trong Settings)
    readonly property color accentHover:     Qt.lighter(accent, 1.12)
    readonly property color accentSoft:      Qt.rgba(accent.r, accent.g, accent.b, 0.18)

    readonly property color textPrimary:     "#f2f3f5"
    readonly property color textSecondary:   "#dbdee1"
    readonly property color textMuted:       "#949ba4"
    readonly property color channelUnread:   "#f2f3f5"
    readonly property color channelMuted:    "#80848e"

    readonly property color success:         "#23a55a"
    readonly property color warning:         "#f0b232"
    readonly property color danger:          "#da373c"
    readonly property color dangerHover:     "#a12828"
    readonly property color linkColor:       "#00a8fc"

    // ── Trạng thái người dùng ──
    readonly property color statusOnline:    "#23a55a"
    readonly property color statusIdle:      "#f0b232"
    readonly property color statusDnd:       "#f23f43"
    readonly property color statusOffline:   "#80848e"

    // ── Tuỳ chọn hiển thị (có thể bật/tắt trong Settings) ──
    property bool compactMessages: false
    property int  chatFontScale:   14        // 13 | 14 | 15 | 16

    // ── Kích thước & chữ ──
    readonly property int radius:     8
    readonly property int radiusSm:   4
    readonly property int radiusLg:   12
    readonly property int spacing:    8
    readonly property int pad:        12

    readonly property int fontTiny:   11
    readonly property int fontSmall:  12
    readonly property int fontNormal: 14
    readonly property int fontMedium: 16
    readonly property int fontLarge:  20
    readonly property int fontTitle:  24

    // ── Helpers dùng chung ──
    function statusColor(status) {
        var s = String(status || "online").toLowerCase()
        if (s === "online")    return statusOnline
        if (s === "idle")      return statusIdle
        if (s === "dnd")       return statusDnd
        return statusOffline
    }

    function statusLabel(status) {
        var s = String(status || "online").toLowerCase()
        if (s === "online")    return "Online"
        if (s === "idle")      return "Idle"
        if (s === "dnd")       return "Do Not Disturb"
        if (s === "invisible") return "Invisible"
        return "Offline"
    }

    function avatarColorForName(name) {
        var base = String(name || "?").toUpperCase()
        var hash = 0
        for (var i = 0; i < base.length; ++i) {
            hash = base.charCodeAt(i) + ((hash << 5) - hash)
        }
        var palette = [
            "#5865f2", "#eb459e", "#23a55a", "#f0b232",
            "#ed4245", "#8e5bdc", "#00a8fc", "#f26522"
        ]
        return palette[Math.abs(hash) % palette.length]
    }

    function avatarInitial(name) {
        var value = String(name || "?").trim()
        if (value.length === 0) return "?"
        for (var i = 0; i < value.length; ++i) {
            var ch = value.charAt(i)
            if (ch !== " " && ch !== "\t" && ch !== "\n" && ch !== "\r") {
                return ch.toUpperCase()
            }
        }
        return value.charAt(0).toUpperCase()
    }

    function formatBytes(bytes) {
        var b = Number(bytes || 0)
        if (b <= 0) return ""
        if (b < 1024) return b + " B"
        if (b < 1024 * 1024) return (b / 1024).toFixed(1) + " KB"
        return (b / (1024 * 1024)).toFixed(2) + " MB"
    }
}
