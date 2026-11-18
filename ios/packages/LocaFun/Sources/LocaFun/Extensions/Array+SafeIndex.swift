//
//  Array+SafeIndex.swift
//
//
//  Created by Dmitrii Kl on 05.09.2022.
//

import Foundation

public extension Array {
    ///  copied from CommonFun as I cannot include the module here
    subscript(safeIndex index: Int) -> Element? {
        guard index >= 0, index < endIndex else {
            return nil
        }
        return self[index]
    }
}
