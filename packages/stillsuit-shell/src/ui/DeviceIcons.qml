pragma Singleton

import QtQuick

QtObject {
    function bluetooth(name: string, icon: string): string {
        switch (icon) {
        case "input-keyboard":
            return "keyboard"
        case "input-mouse":
            return "mouse"
        case "input-gaming":
            return "gamepad"
        case "computer":
            return "laptop"
        case "phone":
            return "phone"
        case "video-display":
            return "monitor"
        case "audio-headset":
        case "audio-headphones":
            return audio(name, false) === "earbuds" ? "earbuds" : "headphones"
        }
        if (icon.indexOf("audio-") === 0 || icon === "multimedia-player")
            return audio(name, false)
        if (!icon) {
            const kind = audio(name, false)
            if (kind === "earbuds" || kind === "headphones")
                return kind
        }
        return "bluetooth"
    }

    function audio(name: string, input: bool): string {
        if (input)
            return "microphone"
        if (/earbuds?|airpods?|buds|in[- ]ear|wf-\w/i.test(name))
            return "earbuds"
        if (/headphones?|headsets?|wh-\w|hd ?\d{3}|quietcomfort/i.test(name))
            return "headphones"
        if (/monitor|display|hdmi|\btv\b/i.test(name))
            return "monitor"
        return "speaker"
    }
}
