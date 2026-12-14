//
//  FileImportHandler.swift
//  SideStore
//
//  Created by Magesh K on 20/09/26.
//  Copyright © 2026 SideStore. All rights reserved.
//

import UIKit
import MinimuxerCommon

@MainActor
public final class FileImportHandler {
    public static let shared = FileImportHandler()

    private var pendingImportIPAURL: URL?

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.flushPendingImport()
        }
    }

    private func flushPendingImport() {
        guard let url = pendingImportIPAURL else { return }
        pendingImportIPAURL = nil
        NotificationCenter.default.post(
            name: AppDelegate.importAppDeepLinkNotification,
            object: nil,
            userInfo: [AppDelegate.importAppDeepLinkURLKey: url]
        )
    }

    @discardableResult
    public func handle(fileURL: URL) -> Bool {
        debugLog("[FileImportHandler] handle(fileURL:) called with URL: \(fileURL)")

        let isSecured = fileURL.startAccessingSecurityScopedResource()
        defer {
            if isSecured {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }

        let ext = fileURL.pathExtension.lowercased()
        if ext == "ipa" {
            return handleIPAImport(fileURL: fileURL)
        } else if AppConstants.Pairing.supportedExtensions.contains(ext) {
            return handlePairingFileImport(fileURL: fileURL)
        }

        debugLog("[FileImportHandler] Unsupported file extension: \(ext)")
        return false
    }

    private func handleIPAImport(fileURL: URL) -> Bool {
        let temporaryDirectory = FileManager.default.uniqueTemporaryURL()
        do {
            try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true, attributes: nil)
        } catch {
            debugLog("[FileImportHandler] Failed to create temp directory for imported IPA: \(error)")
            return false
        }

        let ipa = temporaryDirectory.appendingPathComponent(fileURL.lastPathComponent)
        do {
            try FileManager.default.copyItem(at: fileURL, to: ipa)
        } catch {
            debugLog("[FileImportHandler] Failed to copy imported IPA: \(error)")
            return false
        }

        if UIApplication.shared.applicationState == .active {
            NotificationCenter.default.post(
                name: AppDelegate.importAppDeepLinkNotification,
                object: nil,
                userInfo: [AppDelegate.importAppDeepLinkURLKey: ipa]
            )
        } else {
            self.pendingImportIPAURL = ipa
        }
        return true
    }

    private func handlePairingFileImport(fileURL: URL) -> Bool {
        do {
            let manager = PairingFileManager.shared
            let content = try manager.readPairingContent(from: fileURL)
            do {
                try manager.importPairingContent(content)
                showPairingImportResult(success: true)
            } catch PairingError.ambiguous(_) {
                guard let topVC = UIApplication.shared.topViewController() else { return false }
                let alert = UIAlertController(title: "Choose Pairing Protocol", message: "This file supports both protocols.", preferredStyle: .alert)
                for mode in [PairingProtocol.rppairing, .lockdown] {
                    alert.addAction(UIAlertAction(title: mode == .rppairing ? "Remote Pairing (rppairing)" : "Lockdown", style: .default) { [weak self] _ in
                        do {
                            let saved = try manager.importPairingContent(content, preferred: mode)
                            manager.preferredProtocol = saved.mode
                            manager.persistedActiveProtocol = saved.mode
                            self?.showPairingImportResult(success: true)
                        } catch {
                            self?.showPairingImportResult(success: false)
                        }
                    })
                }
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                topVC.present(alert, animated: true)
            }
            return true
        } catch {
            showPairingImportResult(success: false)
            return false
        }
    }

    private func showPairingImportResult(success: Bool) {
        if let topVC = UIApplication.shared.topViewController() {
            let message = success ? "Pairing File Imported Successfully!" : "Failed to save Pairing File"
            ToastView(text: NSLocalizedString(message, comment: ""), detailText: nil).show(in: topVC)
        }
    }
}
