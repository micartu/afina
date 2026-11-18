//
//  WeakFetcherDelegate.swift
//
//
//  Created by Michael Artuerhof on 21.11.2022.
//

import Foundation

final class WeakFetcherDelegate {
    // here wiki from weaky not from wikipedia :)
    weak var wiki: FetchManagerDelegate?

    init(wiki: FetchManagerDelegate) {
        self.wiki = wiki
    }
}
