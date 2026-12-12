pragma Singleton

import QtQuick

QtObject {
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
