//
//  DummyStorageContextWithoutFetch.swift
//  StorageKit
//
//  Copyright (c) 2017 StorageKit (https://github.com/StorageKit)
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to deal
//  in the Software without restriction, including without limitation the rights
//  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//  copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
//  THE SOFTWARE.
//

@testable import StorageKit

import Foundation

final class DummyStorageContextWithoutFetch {}

extension DummyStorageContextWithoutFetch: StorageIdentifiableContext {}

extension DummyStorageContextWithoutFetch: StorageDeletableContext {
    func delete<T: StorageEntityType>(_: T) throws {}
    func delete<T: StorageEntityType>(_: [T]) throws {}
    func deleteAll<T: StorageEntityType>(_: T.Type) throws {}
}

extension DummyStorageContextWithoutFetch: StorageReadableContext {
    func countObjects<T>(
        of _: T.Type, predicate _: NSPredicate
    ) throws -> Int where T: StorageEntityType {
        return 0
    }

    func directFetch<T>(
        predicate _: NSPredicate?,
        sortDescriptors _: [StorageKitSortDescriptor]?
    ) throws -> [T]? where T: StorageEntityType { return nil }

    func fetch<T>(
        predicate _: NSPredicate?,
        sortDescriptors _: [StorageKitSortDescriptor]?,
        completion _: @escaping ([T]?) -> Void
    ) throws where T: StorageEntityType {}
}

extension DummyStorageContextWithoutFetch: StorageUpdatableContext {
    func update(transform _: @escaping () -> Void) throws {}
}

extension DummyStorageContextWithoutFetch: StorageWritableContext {
    func addOrUpdate<T>(_: T) throws where T: StorageEntityType {}

    func addOrUpdate<T>(_: [T]) throws where T: StorageEntityType {}

    func create<T: StorageEntityType>() -> T? {
        return nil
    }
}
