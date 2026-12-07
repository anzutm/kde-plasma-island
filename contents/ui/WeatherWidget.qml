// WeatherWidget.qml — Plasma Island for KDE Plasma 6
// Clean Kirigami symbolic icons with fallback, temperature unit formatting
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

Item {
    id: root

    readonly property bool   showWidget:     plasmoid.configuration.showWeatherWidget
    readonly property string tempUnit:       plasmoid.configuration.weatherTempUnit
    readonly property int    refreshMinutes: plasmoid.configuration.weatherRefreshInterval
    readonly property string location:       plasmoid.configuration.weatherLocation
    readonly property bool   isAutoLocation: location.trim() === ""
    readonly property bool   isLight:        plasmoid.configuration.themeMode === "light"
    readonly property bool   showTooltips:   plasmoid.configuration.showTooltips !== false
    property real uiScale: 1.0

    onShowWidgetChanged: {
        if (showWidget) {
            refreshTimer.restart()
        } else {
            refreshTimer.stop()
            locationDebounce.stop()
            requestTimeout.stop()
            if (root._activeXhr) {
                root._activeXhr.abort()
                root._activeXhr = null
            }
            root.loading = false
        }
    }
    onTempUnitChanged: {
        if (root._cachedTempC !== "" && root._cachedTempF !== "") {
            root.temp = (root.tempUnit === "F" ? root._cachedTempF : root._cachedTempC) + "°" + root.tempUnit
        } else if (showWidget) {
            fetchWeather()
        }
    }
    onLocationChanged: {
        root._cachedTempC = ""
        root._cachedTempF = ""
        if (showWidget) locationDebounce.restart()
    }
    onRefreshMinutesChanged: {
        if (showWidget) refreshTimer.restart()
    }

    visible:        showWidget
    implicitWidth:  showWidget ? row.implicitWidth + Math.round(18 * uiScale) : 0
    implicitHeight: Math.round(34 * uiScale)

    property string temp:         "--"
    property string _cachedTempC: ""
    property string _cachedTempF: ""
    property string weatherCode:  "113"
    property bool   loading:      true
    property bool   hasError:     false
    property var    _activeXhr:   null

    function codeToIcon(code) {
        const c = parseInt(code)
        if (c === 113)                                  return "weather-clear-symbolic"
        if (c === 116)                                  return "weather-few-clouds-symbolic"
        if ([119, 122].includes(c))                     return "weather-overcast-symbolic"
        if ([143, 248, 260].includes(c))                return "weather-fog-symbolic"
        if ([176, 263, 266, 293, 296, 353].includes(c)) return "weather-showers-scattered-symbolic"
        if ([299, 302, 305, 308, 356, 359].includes(c)) return "weather-showers-symbolic"
        if ([200, 386, 389, 392, 395].includes(c))      return "weather-storm-symbolic"
        if (c >= 179 && c <= 395)                       return "weather-snow-symbolic"
        return "weather-clouds-symbolic"
    }

    function fetchWeather() {
        if (!root.showWidget) return
        if (root._activeXhr) {
            root._activeXhr.abort()
            root._activeXhr = null
        }

        root.loading  = true
        root.hasError = false
        const loc  = root.location.trim()
        const unit = root.tempUnit === "F" ? "u" : "m"
        // encodeURIComponent sanitizes location for HTTP query; empty loc uses wttr.in IP geolocation
        const url  = `https://wttr.in/${encodeURIComponent(loc)}?format=j1&${unit}`

        const xhr = new XMLHttpRequest()
        root._activeXhr = xhr
        requestTimeout.restart()

        xhr.onerror = function() {
            if (root._activeXhr !== xhr) return
            requestTimeout.stop()
            root._activeXhr = null
            root.loading = false
            root.hasError = true
        }
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || root._activeXhr !== xhr) return
            requestTimeout.stop()
            root._activeXhr = null
            if (xhr.status === 200) {
                try {
                    const data = JSON.parse(xhr.responseText)
                    const cc   = data.current_condition[0]
                    root._cachedTempC = String(cc.temp_C)
                    root._cachedTempF = String(cc.temp_F)
                    const t    = root.tempUnit === "F" ? root._cachedTempF : root._cachedTempC
                    root.temp        = t + "°" + root.tempUnit
                    root.weatherCode = cc.weatherCode
                    root.hasError    = false
                } catch(e) {
                    root.hasError = true
                }
            } else {
                root.hasError = true
            }
            root.loading = false
        }
        xhr.open("GET", url)
        xhr.send()
    }

    Timer {
        id: requestTimeout
        interval: 10000
        repeat:   false
        onTriggered: {
            if (root._activeXhr) {
                const xhr = root._activeXhr
                root._activeXhr = null
                xhr.abort()
                root.loading = false
                root.hasError = true
            }
        }
    }

    Timer {
        id: locationDebounce
        interval: 400
        repeat:   false
        onTriggered: if (root.showWidget) root.fetchWeather()
    }

    Timer {
        id: refreshTimer
        interval:         Math.max(1, parseInt(root.refreshMinutes) || 10) * 60000
        running:          root.showWidget
        repeat:           true
        triggeredOnStart: true
        onTriggered:      root.fetchWeather()
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Math.round(6 * root.uiScale)

        Kirigami.Icon {
            source:           root.codeToIcon(root.weatherCode)
            implicitWidth:    Math.round(15 * root.uiScale)
            implicitHeight:   Math.round(15 * root.uiScale)
            anchors.verticalCenter: parent.verticalCenter
            isMask:           true
            color:            root.isLight ? "#18181b" : "white"
            visible:          !(root.loading && root.temp === "--")
        }

        PC3.Label {
            text:             (root.loading && root.temp === "--") ? "⏳" : (root.hasError && root.temp === "--" ? i18n("N/A") : root.temp)
            font.pixelSize:   Math.round(12 * root.uiScale)
            font.weight:      Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
            color:            (root.hasError && root.temp === "--")
                              ? (root.isLight ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(1, 1, 1, 0.4))
                              : (root.isLight ? "#18181b" : "white")
        }
    }

    readonly property string locationLabel: root.isAutoLocation
                                          ? i18n("Auto-detected via IP")
                                          : root.location.trim()

    MouseArea {
        id: weatherMouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape:  Qt.PointingHandCursor
        onClicked: {
            weatherTip.hideToolTip()
            root.fetchWeather()
        }

        PlasmaCore.ToolTipArea {
            id: weatherTip
            anchors.fill: parent
            visible:      root.showTooltips
            enabled:      root.showTooltips
            active:       root.showTooltips
            interactive:  false
            location:     Plasmoid.location
            textFormat:   Text.PlainText
            mainText:     root.loading
                          ? i18n("Fetching weather...")
                          : i18n("Weather: %1", root.temp)
            subText:      root.loading
                          ? root.locationLabel
                          : (root.hasError
                             ? i18n("%1 — Refresh failed, click to retry", root.locationLabel)
                             : i18n("%1 — Click to refresh", root.locationLabel))
        }
    }
}
