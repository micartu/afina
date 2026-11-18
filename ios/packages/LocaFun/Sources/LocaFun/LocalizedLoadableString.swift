//
//  LocalizedLoadableString.swift
//  LocaFun
//
//  Created by Michael Artuerhof on 20.04.2026.
//

public struct LocalizedLoadableString: Codable, Equatable {
    public let ru: String?
    public let en: String?
    public let uz: String?
    public let kk: String?

    public init(ru: String?, en: String?, uz: String?, kk: String?) {
        self.ru = ru
        self.en = en
        self.uz = uz
        self.kk = kk
    }
}
