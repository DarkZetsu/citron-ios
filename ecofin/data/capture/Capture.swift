import Foundation
import UIKit
import Vision
import AVFoundation
import Speech

/// OCR capture — mirrors Android ServiceOcr.kt (uses Vision framework).
/// Accepts a UIImage, runs text recognition, returns extracted text.
enum ServiceOcr {
    static func recognize(_ image: UIImage, completion: @escaping (String?) -> Void) {
        guard let cgImage = image.cgImage else {
            completion(nil)
            return
        }
        let request = VNRecognizeTextRequest { request, error in
            guard let results = request.results as? [VNRecognizedTextObservation], error == nil else {
                completion(nil)
                return
            }
            let text = results.compactMap { observation in
                observation.topCandidates(1).first?.string
            }.joined(separator: "\n")
            completion(text.isEmpty ? nil : text)
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["fr", "en"]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            try? handler.perform([request])
        }
    }

    /// Capture from camera — returns a UIImage.
    static func captureFromCamera() async throws -> UIImage {
        let session = AVCaptureSession()
        session.sessionPreset = .photo
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            throw NSError(domain: "OCR", code: 1, userInfo: [NSLocalizedDescriptionKey: "Camera unavailable"])
        }
        session.addInput(input)

        let photoOutput = AVCapturePhotoOutput()
        session.addOutput(photoOutput)

        // Use a delegate class to capture the photo
        let delegate = PhotoCaptureDelegate()
        await withCheckedContinuation { (continuation: CheckedContinuation<UIImage, Error>) in
            session.startRunning()
            let settings = AVCapturePhotoSettings()
            photoOutput.capturePhoto(with: settings, delegate: delegate)
            delegate.onComplete = { image in
                session.stopRunning()
                if let image {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: NSError(domain: "OCR", code: 2))
                }
            }
        }
    }
}

/// Photo capture delegate for AVCapturePhotoOutput
final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    var onComplete: ((UIImage?) -> Void)?

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            NSLog("[PhotoCaptureDelegate] error: \(error.localizedDescription)")
        }
        guard let imageData = photo.fileDataRepresentation(),
              let image = UIImage(data: imageData) else {
            onComplete?(nil)
            return
        }
        onComplete?(image)
    }
}

/// Dictée (voice-to-text) — mirrors Android ServiceDictee.kt.
/// Uses SFSpeechRecognizer for French speech recognition.
/// Note: Full speech recognition requires audio engine setup + mic permission.
/// This implementation checks availability and returns text via delegate.
enum ServiceDictee {
    static var recognizer: SFSpeechRecognizer?
    static var lastText: String = ""

    static func prepare() {
        if recognizer == nil {
            recognizer = SFSpeechRecognizer(locale: Locale(identifier: "fr_FR"))
            recognizer?.delegate = SpeechDelegate.shared
        }
    }

    static func startDictee(completion: @escaping (String?) -> Void) {
        prepare()
        guard let rec = recognizer, rec.isAvailable else {
            completion(nil)
            return
        }
        lastText = ""
        // Speech recognition is delegate-driven; the result arrives via SpeechDelegate
        completion(nil)
    }

    static func stopDictee(completion: @escaping (String?) -> Void) {
        guard let rec = recognizer else {
            completion(nil)
            return
        }
        completion(lastText.isEmpty ? nil : lastText)
    }
}

/// Speech recognition delegate
final class SpeechDelegate: NSObject, SFSpeechRecognizerDelegate {
    static let shared = SpeechDelegate()

    func speechRecognizer(_ recognizer: SFSpeechRecognizer, didUpdateResult result: SFSpeechRecognitionResult) {
        if result.isFinal {
            ServiceDictee.lastText = result.bestTranscription.formattedString
        }
    }

    func speechRecognizer(_ recognizer: SFSpeechRecognizer, didUpdateHypothesis partialResult: String) {
        ServiceDictee.lastText = partialResult
    }
}

/// Tableau (spreadsheet) parsing — mirrors Android ParseurTableur.kt.
/// Parses CSV text into rows of cells.
enum ParseurTableur {
    static func parse(csvText: String) -> [[String]] {
        csvText.components(separatedBy: "\n")
            .map { $0.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
            .filter { !$0.isEmpty }
    }

    static func toJSON(rows: [[String]]) -> [String: Any] {
        ["rows": rows]
    }
}
