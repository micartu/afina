//
//  Storage+Coding.swift
//
//
//  Created by Michael Artuerhof on 11.02.2022.
//

import Foundation
import StorageKit

public extension Storage {
    func set<T: Encodable>(data: T, for key: String, completion: @escaping (() -> Void)) {
        performBackgroundTask { [weak self] ctx in
            guard let ctx = ctx else { completion(); return }
            self?.save(data: [key: data], in: ctx)
            completion()
        }
    }

    func save<T: Encodable>(data: [String: T], in ctx: StorageContext) {
        do {
            let objs: [CJSONEntity] = data.compactMap { [weak self] key, value in
                self?.deleteRecordWith(key: key, in: ctx)
                let json = try? JSONEncoder().encode(value)
                if let obj: CJSONEntity = try? ctx.create() {
                    obj.id = key
                    obj.json = json ?? Data()
                    obj.date = Date()
                    return obj
                }
                return nil
            }
            try ctx.addOrUpdate(objs)
        } catch {
            print("error in storage: while creating a json objects > \(error)")
        }
    }

    func save<T: Encodable>(data: [String: T], completion: @escaping (() -> Void)) {
        performBackgroundTask(syncWithMainContext: true) { [weak self] ctx in
            guard let ctx else { completion(); return }
            self?.save(data: data, in: ctx)
            completion()
        }
    }

    private func predicate(_ key: String) -> NSPredicate {
        return NSPredicate(format: "id == [n] %@", key)
    }

    private func containsPredicate(_ key: String) -> NSPredicate {
        return NSPredicate(format: "id CONTAINS[cd] %@", key)
    }

    private var defSort: [StorageKitSortDescriptor]? {
        return [StorageKitSortDescriptor(key: "date")]
    }

    func getDirect<T: Decodable>(for key: String) -> [T]? {
        guard let ctx = mainContext else { return nil }
        return get(for: key, in: ctx)
    }

    func getDirect<T: Decodable>(for key: String, expireInterval: TimeInterval) -> [T]? {
        guard let ctx = mainContext else { return nil }
        return get(for: key, expireInterval: expireInterval, in: ctx)
    }

    func get<T: Decodable>(for key: String, in ctx: StorageContext) -> [T]? {
        let res: [CJSONEntity]? = try? ctx.directFetch(
            predicate: containsPredicate(key), sortDescriptors: defSort
        )
        if let objs = res {
            let decoded = objs.compactMap {
                try? JSONDecoder().decode(
                    T.self,
                    from: $0.json ?? Data()
                )
            }
            return decoded
        }
        return nil
    }

    func get<T: Decodable>(for key: String, expireInterval: TimeInterval, in ctx: StorageContext) -> [T]? {
        let now = Date()
        let res: [CJSONEntity]? = try? ctx.directFetch(
            predicate: containsPredicate(key), sortDescriptors: defSort
        )?.filter({ now <= ($0.date ?? now).addingTimeInterval(expireInterval) })
        if let objs = res {
            let decoded = objs.compactMap {
                try? JSONDecoder().decode(
                    T.self,
                    from: $0.json ?? Data()
                )
            }
            return decoded
        }
        return nil
    }

    func get<T: Decodable>(for key: String, completion: @escaping ((T?) -> Void)) {
        performBackgroundTask { [weak self] ctx in
            guard let ctx = ctx,
                  let self = self
            else { completion(nil); return }
            try? ctx.fetch(
                predicate: self.predicate(key),
                sortDescriptors: self.defSort
            ) { (res: [CJSONEntity]?) in
                if let obj = res?.first {
                    let decoded = try? JSONDecoder().decode(
                        T.self,
                        from: obj.json ?? Data()
                    )
                    completion(decoded)
                } else {
                    completion(nil)
                }
            }
        }
    }

    func all<T: Decodable>(for key: String, completion: @escaping (([T]?) -> Void)) {
        performBackgroundTask { [weak self] ctx in
            guard let ctx = ctx,
                  let self = self
            else { completion(nil); return }
            try? ctx.fetch(
                predicate: self.containsPredicate(key),
                sortDescriptors: self.defSort
            ) { (res: [CJSONEntity]?) in
                if let objs = res {
                    let decoded = objs.compactMap {
                        try? JSONDecoder().decode(
                            T.self,
                            from: $0.json ?? Data()
                        )
                    }
                    completion(decoded)
                } else {
                    completion(nil)
                }
            }
        }
    }

    func deleteRecordWith(key: String, in ctx: StorageContext) {
        let res: [CJSONEntity]? = try? ctx.directFetch(
            predicate: predicate(key),
            sortDescriptors: defSort
        )
        if let objs = res {
            try? ctx.delete(objs)
        }
    }

    func deleteRecordWith(key: String, completion: @escaping (() -> Void)) {
        performBackgroundTask { [weak self] ctx in
            guard let ctx = ctx,
                  let self = self
            else { completion(); return }
            try? ctx.fetch(
                predicate: self.predicate(key),
                sortDescriptors: self.defSort
            ) { (res: [CJSONEntity]?) in
                if let objs = res {
                    try? ctx.delete(objs)
                }
                completion()
            }
        }
    }
}
