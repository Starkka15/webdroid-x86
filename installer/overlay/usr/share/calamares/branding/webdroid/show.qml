/* WebDroid x86's installer: what it shows while it installs. From Calamares' default slideshow.
 *
 *   SPDX-FileCopyrightText: 2015 Teo Mrnjavac <teo@kde.org>
 *   SPDX-FileCopyrightText: 2018 Adriaan de Groot <groot@kde.org>
 *   SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick 2.15;
import calamares.slideshow 1.0;

Presentation
{
    id: presentation

    Timer {
        interval: 12000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    component Page: Slide {
        property string heading
        property string line
        anchors.fill: parent

        Image {
            id: moon
            source: "logo.png"
            width: 96; height: 96
            sourceSize.width: 96; sourceSize.height: 96
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: headingText.top
            anchors.bottomMargin: 28
        }
        Text {
            id: headingText
            text: parent.heading
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -24
            font.family: "PreludeWGL"
            font.weight: Font.Light
            font.pixelSize: 40
            color: "#ffffff"
        }
        Text {
            text: parent.line
            anchors.top: headingText.bottom
            anchors.topMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width - 80, 640)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            font.family: "Prelude"
            font.pixelSize: 19
            lineHeight: 1.2
            color: "#b8ccf7"
        }
    }

    Page {
        heading: "webOS, all the way"
        line: "WebDroid x86 starts straight into webOS: cards, Just type, the launcher and the dock."
    }
    Page {
        heading: "Cards for everything"
        line: "webOS apps and Android apps each open in a card. Flick a card up to close it."
    }
    Page {
        heading: "Almost there"
        line: "When it's done, remove the installer drive and restart. First Use will take it from there."
    }

    function onActivate() { presentation.currentSlide = 0; }
    function onLeave() { }
}
