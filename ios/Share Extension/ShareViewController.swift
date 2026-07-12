//
//  ShareViewController.swift
//  Share Extension
//
//  Receives files/photos/videos shared into Sophie and hands them to the app
//  via the shared App Group. Backed by the receive_sharing_intent plugin.
//
import receive_sharing_intent

class ShareViewController: RSIShareViewController {

    // Open Sophie automatically after the user taps Post/Send.
    override func shouldAutoRedirect() -> Bool {
        return true
    }
}
