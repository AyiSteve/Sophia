//
//  ShareViewController.swift
//  Share Extension
//
//  Receives files / photos / videos shared into Sophie from other apps and hands
//  them to the app through the shared App Group. Subclasses the extension-local
//  RSIShareViewController (compiled from RSIShareViewController.swift), so the
//  extension needs no Flutter-dependent pod.
//
import UIKit

class ShareViewController: RSIShareViewController {

    // Open Sophie automatically once the user taps Post/Send in the share sheet.
    override func shouldAutoRedirect() -> Bool {
        return true
    }
}
