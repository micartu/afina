//
//  Dictionary+Map.swift
//
//
//  Created by Michael Artuerhof on 17.05.2023.
//

import Foundation

public extension Dictionary {
    /**
     maps one dict into another one
     based on the given transform function

     the method is faster then the use of a standard one impl

        [U: V](
            uniqueKeysWithValues: compactMap { key, value in closure(key, value) }
        )

     tested with:

     func genDict(count: Int) -> [String: String] {
         var out = [String: String]()
         out.reserveCapacity(count)
         (0 ..< count).forEach { out["key_\($0)"] = "\($0)" }
         return out
     }

     func testMappedDictSpeedStan() {
         let kBig = genDict(count: 10000000)
         measure {
             _ = kBig.mappedStandard { key, value in (value, key) }
         }
     }

     func testMappedDictSpeedExp() {
         let kBig = genDict(count: 10000000)
         measure {
             _ = kBig.mappedExp { key, value in (value, key) }
         }
     }

     where mappedExp = current implementation
     */
    func mapped<U, V>(_ transform: (Key, Value) -> (U, V)?) -> [U: V] {
        var ret = [U: V]()
        ret.reserveCapacity(capacity)
        for (k0, v0) in self {
            if let (k1, v1) = transform(k0, v0) {
                ret[k1] = v1
            }
        }
        return ret
    }
}
