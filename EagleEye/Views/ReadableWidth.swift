//
//  ReadableWidth.swift
//  EagleEye
//
//  Keeps long-form screens comfortable on iPad. A scroll view's content
//  otherwise stretches to the full window — on an 11" iPad that's ~130
//  characters a line for a bill summary, well past what reads easily, with
//  cards and buttons pulled edge to edge. On iPhone the cap is wider than the
//  screen, so nothing changes there.
//

import SwiftUI

extension View {
    /// Caps the view at a readable width and centers it in whatever space its
    /// container offers. Apply to the content *inside* a `ScrollView`, so the
    /// scroll area (and its indicators) still spans the window.
    func readableContentWidth(_ maxWidth: CGFloat = 700) -> some View {
        frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}
