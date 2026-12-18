pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia

// The still stays underneath until the decoder has a picture. No audio device.
VideoOutput {
    id: view
    required property string path
    required property bool running
    required property int fit
    fillMode: fit === Image.PreserveAspectFit ? VideoOutput.PreserveAspectFit : fit === Image.Stretch ? VideoOutput.Stretch : VideoOutput.PreserveAspectCrop
    visible: sourceRect.width > 0 && player.error === MediaPlayer.NoError
    MediaPlayer {
        id: player
        source: view.path ? "file://" + view.path.split("/").map(encodeURIComponent).join("/") : ""
        videoOutput: view
        audioOutput: null
        loops: MediaPlayer.Infinite
        autoPlay: view.running
    }
    onRunningChanged: {
        if (running)
            player.play();
        else if (player.playbackState === MediaPlayer.PlayingState)
            player.pause();
    }
}
