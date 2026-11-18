//
//  LangDesc.swift
//  LocaFun
//
//  Created by Michael Artuerhof on 19.06.2025.
//

public struct LangDesc: Codable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}
