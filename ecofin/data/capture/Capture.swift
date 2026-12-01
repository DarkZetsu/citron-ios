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

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [.preferredNetworks: .wifi])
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
        await withCheckedContinuation { continuation in
            session.startRunning()
            let settings = AVCapturePhotoSettings()
            photoOutput.capturePhoto(with: settings, completionHandler: { photo, _ in
                session.stopRunning()
                if let imageData = photo?.fileDataRepresentation(),
                   let image = UIImage(data: imageData) {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: NSError(domain: "OCR", code: 2))
                }
            })
        }
    }
}

/// Dictée (voice-to-text) — mirrors Android ServiceDictee.kt.
/// Uses SFSpeechRecognizer for French speech recognition.
enum ServiceDictee {
    private static var recognizer: SFSpeechRecognizer?

    static func prepare() {
        if recognizer == nil {
            recognizer = SFSpeechRecognizer(locale: Locale(identifier: "fr_FR"))
        }
    }

    static func startDictee(completion: @escaping (String?) -> Void) {
        prepare()
        guard let rec = recognizer, rec.isAvailable else {
            completion(nil)
            return
        }
        rec.start { error in
            if let error = error {
                completion(nil)
                return
            }
        }
    }

    static func stopDictee(completion: @escaping (String?) -> Void) {
        guard let rec = recognizer else {
            completion(nil)
            return
        }
        rec.stop()
        rec.delegate = nil
        // Best-effort: return last transcribed text
        completion(rec.isAvailable ? "" : nil)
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
