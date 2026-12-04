//  FourfoldHelpView.swift — HELP ferry (2026-12-03): the header's ? opens a local copy of the Fourfold help HTML.
//
//  The page is Paul's guide, bundled as a FOLDER reference (`Docs/manual/fourfold-guide/` → `fourfold-guide/` in the
//  bundle: index.html + img/), loaded OFFLINE via `loadFileURL` with read access to the folder so the relative
//  `img/…` references resolve. It ships in BOTH the app and the AUv3 (project.yml adds the folder to the FourfoldEngine
//  template's resources). Resource lookup uses `Bundle(for:)` a marker class — NOT `Bundle.main` — because an AU
//  extension loaded into a host (AUM) has `Bundle.main` = the HOST app, not the appex; `Bundle(for:)` resolves to
//  whichever bundle this code (and the resource beside it) actually lives in.

import SwiftUI
import UIKit
import WebKit

/// A token whose bundle is the one this shared code — and the help HTML resource — is compiled into (app OR appex).
private final class FourfoldHelpBundleToken {}

/// Bridges the title-bar search button to the web view's native Find-on-page (`UIFindInteraction`, iOS 16+). Holds a weak
/// ref to the WKWebView the representable makes; the button calls `presentFind()`. On iOS 15 (the floor) find is unavailable,
/// so `available` is false and the button hides — the only runtime we've RUN on is iPadOS 26/27, which has it.
final class FourfoldHelpController: ObservableObject {
    weak var web: WKWebView?
    var available: Bool { if #available(iOS 16.0, *) { return true } else { return false } }
    func presentFind() { if #available(iOS 16.0, *) { web?.findInteraction?.presentFindNavigator(showingReplace: false) } }
}

enum FourfoldHelp {
    /// The bundled guide's index.html (inside the `fourfold-guide` folder reference), or nil if missing (the view shows a fallback).
    static var url: URL? { Bundle(for: FourfoldHelpBundleToken.self).url(forResource: "index", withExtension: "html", subdirectory: "fourfold-guide") }
}

/// A WKWebView that loads a local file URL once and allows its own directory for relative assets. Read-only help:
/// no back/forward, no external navigation (a tap on an off-site link is cancelled — this is a local manual).
private struct FourfoldHelpWebView: UIViewRepresentable {
    let url: URL
    var controller: FourfoldHelpController
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.suppressesIncrementalRendering = false
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.contentInsetAdjustmentBehavior = .never
        if #available(iOS 16.0, *) { web.isFindInteractionEnabled = true }   // native Find-on-page (search/find facility — the magnifier button + Cmd+F present it)
        controller.web = web
        web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        return web
    }
    func updateUIView(_ web: WKWebView, context: Context) {}
    final class Coordinator: NSObject, WKNavigationDelegate {
        // keep it a local manual: allow the initial file load, cancel anything that would navigate off the file
        func webView(_ web: WKWebView, decidePolicyFor nav: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let u = nav.request.url, u.isFileURL || nav.navigationType == .other { decisionHandler(.allow) } else { decisionHandler(.cancel) }
        }
    }
}

/// HELP overlay §: the same non-modal card chrome as the settings sheet (one overlay at a time) — a titled bar with a
/// close button over the web view, framed to the container by the caller.
struct FourfoldHelpSheet: View {
    var containerW: CGFloat
    var containerH: CGFloat
    var headerBottomY: CGFloat
    let onClose: () -> Void

    @StateObject private var controller = FourfoldHelpController()

    var body: some View {
        let topPad: CGFloat = 8
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("HELP").font(.system(size: 13, weight: .heavy, design: .monospaced)).tracking(1.5).foregroundColor(Color(hex: 0xAAB0BA))
                Spacer()
                if controller.available {   // the native Find-on-page (iOS 16+); hidden on iOS 15 where WKWebView has no find
                    Button(action: { controller.presentFind() }) {
                        Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundColor(Color(hex: 0xDFE3EA))
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Find in help")
                }
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundColor(Color(hex: 0xDFE3EA))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Close help")
            }
            .padding(.leading, 16).padding(.trailing, 4).frame(height: 44)
            Divider().background(Color(hex: 0x25272D))
            Group {
                if let url = FourfoldHelp.url {
                    FourfoldHelpWebView(url: url, controller: controller)
                } else {
                    Text("Help is unavailable in this build.").font(.system(size: 14)).foregroundColor(Color(hex: 0x8A909A))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(width: max(0, containerW), height: max(0, containerH - headerBottomY - topPad - 16), alignment: .top)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0x15171C)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: 0x25272D), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .offset(y: headerBottomY + topPad)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Help")
    }
}
