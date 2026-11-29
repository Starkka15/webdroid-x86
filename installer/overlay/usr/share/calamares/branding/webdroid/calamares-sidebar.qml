/* WebDroid x86's installer: the steps along the bottom, in webOS First Use's colors (its list
   selection gradient for the current step). From BlissOS's calamares-sidebar.qml.

   SPDX-FileCopyrightText: 2020 Adriaan de Groot <groot@kde.org>
   SPDX-FileCopyrightText: 2021 Anke Boersma <demm@kaosx.us>
   SPDX-License-Identifier: GPL-3.0-or-later
*/

import io.calamares.ui 1.0
import io.calamares.core 1.0

import QtQuick 2.3
import QtQuick.Layouts 1.3

Rectangle {
    id: sideBar
    height: 52
    width: parent ? parent.width : 0
    // webOS's command menu: dark charcoal, a little lighter at the top
    gradient: Gradient {
        GradientStop { position: 0.0; color: "#333333" }
        GradientStop { position: 1.0; color: "#1a1a1a" }
    }

    Rectangle {   // a hairline over the bar, as webOS's headers and menus have
        anchors.top: parent.top
        width: parent.width
        height: 1
        color: "#1affffff"
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 8

        Image {
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 8
            width: 32
            height: 32
            sourceSize.width: 32
            sourceSize.height: 32
            source: "file:/" + Branding.imagePath(Branding.ProductLogo)
        }

        Repeater {
            model: ViewManager
            Rectangle {
                property bool current: index == ViewManager.currentStepIndex
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                height: 34
                radius: 7
                gradient: Gradient {
                    GradientStop { position: 0.0; color: current ? "#cc609acc" : "transparent" }
                    GradientStop { position: 1.0; color: current ? "#cc3c7baf" : "transparent" }
                }

                Text {
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: display
                    elide: Text.ElideRight
                    font.family: "Prelude"
                    font.pixelSize: 16
                    font.bold: current
                    color: current ? "#ffffff" : (index < ViewManager.currentStepIndex ? "#ffffff" : "#b8ccf7")
                    opacity: index > ViewManager.currentStepIndex ? 0.7 : 1.0
                }
            }
        }
    }
}
