import QtQuick
import QtMultimedia

Item {
    id: root
    anchors.fill: parent

    CaptureSession {
        id: session
        camera: camDevice
        videoOutput: output
        imageCapture: imgCap
        recorder: vidRec
    }

    Camera {
        id: camDevice
        active: true
        onErrorOccurred: function(error, errorString) {
            backend.reportCameraError(errorString)
        }
    }

    ImageCapture {
        id: imgCap
        onImageSaved: function(id, fileName) {
            backend.finalizeCapturedPhoto(fileName)
        }
        onErrorOccurred: function(id, error, errorString) {
            backend.reportCameraError(errorString)
        }
    }

    MediaRecorder {
        id: vidRec
        onErrorOccurred: function(error, errorString) {
            backend.setRecordingState(false)
            backend.reportCameraError(errorString)
        }
    }

    VideoOutput {
        id: output
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        transform: Scale {
            origin.x: output.width / 2
            xScale: backend.mirror ? -1 : 1
        }
    }

    Connections {
        target: backend
        function onCapturePhotoRequested(targetPath) {
            imgCap.captureToFile(targetPath)
        }
        function onToggleVideoRecordRequested(start, targetPath) {
            if (start) {
                vidRec.outputLocation = "file://" + targetPath
                vidRec.record()
            } else {
                vidRec.stop()
            }
        }
    }
}
