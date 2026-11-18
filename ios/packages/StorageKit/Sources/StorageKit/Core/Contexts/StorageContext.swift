//
//  StorageContext.swift
//  Bork
//
//  Created by Michael Artuerhof on 13.10.2020.
//  Copyright © 2020 Bork. All rights reserved.
//

import Foundation

enum AssociatedKeys {
    static var identifier: UInt8 = 0
}

/// This protocol provides an identifier for the context.
public protocol StorageIdentifiableContext: AnyObject {
    /// Context identifier. By default it's an unique UUID string by default implemented in a protocol extension.
    var identifier: String { get }
}

extension StorageIdentifiableContext {
    private(set) var iidentifier: String? {
        get {
            return objc_getAssociatedObject(self, &AssociatedKeys.identifier) as? String
        }
        set(newValue) {
            objc_setAssociatedObject(
                self,
                &AssociatedKeys.identifier,
                newValue,
                objc_AssociationPolicy.OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
        }
    }

    public var identifier: String {
        guard let identifier = iidentifier else {
            let uuid = UUID().uuidString
            iidentifier = uuid
            return uuid
        }

        return identifier
    }
}

/// This protocol adds the functionality to create and add entities in the database.
public protocol StorageWritableContext: AnyObject {
    /**
         Use this method to create a new entity.

         Example:
         ```
         do {
             try let entity: MyEntity = context.create()
         } catch {}
         ```
         **Note:**

         Since the return value of this method is a generic, you must specify the entity type
         to let the compiler infer the type. As you can see in the example above, you must add an explicit
         type for the variable `entity`

         - Returns: The entity created.
         - Throws: StorageKitErrors.Entity.wrongType
     */
    func create<T: StorageEntityType>() throws -> T?

    /**
         Use this method to add a entity in the database.

         Example:
         ```
         do {
             try let entity: MyEntity = context.create()
             entity.myProperty = "Hello"

             try context.add(entity)
         } catch {}
         ```

         If an object with the same primary key exists in the storage, the object will be updated with `entity`

         - Parameter entity: Entity to add in the database.
         - Throws: StorageKitErrors.Entity.wrongType
     */
    func addOrUpdate<T: StorageEntityType>(_ entity: T) throws

    /**
         Use this method to add an array of entities in the database.

         Example:
         ```
         do {
             try let entity: MyEntity = context.create()
             entity.myProperty = "Hello"
             try let entity2: MyEntity = context.create()
             entity.myProperty = "Hello 2"
             try let entity3: MyEntity = context.create()
             entity.myProperty = "Hello 3"

             try context.add([entity, entity2, entity3])
         } catch {}
         ```

         For every `entity` in `entities`, If an object with the same primary key
         exists in the storage, the object will be updated with `entity`

         - Parameter entities: Array of entities to add in the database.
         - Throws: StorageKitErrors.Entity.wrongType
     */

    func addOrUpdate<T: StorageEntityType>(_ entities: [T]) throws
}

/// This protocol adds the functionality to fetch entities from the database.
public protocol StorageReadableContext: AnyObject {
    typealias FetchCompletionClosure<T> = ([T]?) -> Void

    /**
        Use this method to fetch entities from the database.
        You can also specify a predicate to filter the entity to fetch
        and an array of sort descriptors to order the result.

        Example:
        ```
        context.fetch { (result: [MyEntity]?) in

        }
        ```
        **Note:**

        Since the return is a generic optional array, you must add the type of entities
        which you want to fetch explicitly. As you can see in the example above,
        we have specified the type `[MyEntity]?` as result type. Remember
        to use `?` since it may be an optional array.

        - Parameter completion: Closure which contains the entity fetched.
        It has as parameter an optional array which contains the fetch result.
        - Throws: StorageKitErrors.Entity.wrongType
     */
    func fetch<T: StorageEntityType>(completion: @escaping FetchCompletionClosure<T>) throws

    /**
     Use this method to fetch entities from the database without any delay
     but it must be called from the same queue where the context was created!

     Example:
     ```
     let result: [MyEntity]? = try? context.directFetch()
     ```

     - Throws: StorageKitErrors.Entity.wrongType
     */
    func directFetch<T: StorageEntityType>() throws -> [T]?

    /**
     Use this method to fetch entities from the database without any delay
     but it must be called from the same queue where the context was created!

     Example:
     ```
     let result: [MyEntity]? = try? context.directFetch(
        predicate: NSPredicate(format: "id == [n] %@", "hoho"),
        sortDescriptors: [StorageKitSortDescriptor(key: "date")]
     )
     ```

     - Parameter predicate: `NSPredicate` object to filter the entity to fetch.
         Pass `nil` if you don't want any filter applied.
     - Parameter sortDescriptors: Array of `SortDescriptor` to order the result.
     Pass `nil` if you don't want any order applied.
     - Parameter completion: Closure which contains the entity fetched. It has as parameter
         an optional array which contains the fetch result.
     - Throws: StorageKitErrors.Entity.wrongType
     */
    func directFetch<T: StorageEntityType>(
        predicate: NSPredicate?,
        sortDescriptors: [SortDescriptor]?
    ) throws -> [T]?

    /**
      Counts objects for the given predicate

     - Parameter predicate: `NSPredicate` object to count entities
     */
    func countObjects<T: StorageEntityType>(
        of type: T.Type,
        predicate: NSPredicate
    ) throws -> Int

    /**
         Use this method to fetch entities from the database.
         You can also specify a predicate to filter the entity to fetch and an array of
         sort descriptors to order the result.

         Example:
         ```
         context.fetch { (result: [MyEntity]?) in

         }
         ```
         **Note:**

         Since the return is a generic optional array, you must add the type of entities
         which you want to fetch explicitly.  As you can see in the example above,
         we have specified the type `[MyEntity]?` as result type.
         Remember to use `?` since it may be an optional array.

         - Parameter predicate: `NSPredicate` object to filter the entity to fetch.
             Pass `nil` if you don't want any filter applied.
         - Parameter sortDescriptors: Array of `SortDescriptor` to order the result.
         Pass `nil` if you don't want any order applied.
         - Parameter completion: Closure which contains the entity fetched. It has as parameter
             an optional array which contains the fetch result.
         - Throws: StorageKitErrors.Entity.wrongType
     */
    func fetch<T: StorageEntityType>(
        predicate: NSPredicate?,
        sortDescriptors: [SortDescriptor]?,
        completion: @escaping FetchCompletionClosure<T>
    ) throws
}

public extension StorageReadableContext {
    func fetch<T: StorageEntityType>(completion: @escaping FetchCompletionClosure<T>) throws {
        try fetch(predicate: nil, sortDescriptors: nil, completion: completion)
    }

    func directFetch<T: StorageEntityType>() throws -> [T]? {
        return try directFetch(predicate: nil, sortDescriptors: nil)
    }
}

/// This protocol adds the functionality to update entities in the database.
public protocol StorageUpdatableContext: AnyObject {
    /**
         Use this method to update entities in the database.
         You can update the entity data inside the closure to allow StorageKit to keep the persistence of these changes.

         Example:
         ```
         do {
             try context.update {
                 entity.myProperty = "Hello"
                 entity2.myProperty = "Hello 2"
             }
         } catch {}
         ```

         **Note:**

         Realm: This method doesn't have any effects if used with entities not
         added in the database with the method `add`

         - Parameter transform: Closure which must contain your implementation to update the entity data.
         - Throws: The error depends on database used (CoreData and Realm).
     */
    func update(transform: @escaping () -> Void) throws
}

/// This protocol adds the functionality to delete entities from the database.
public protocol StorageDeletableContext: AnyObject {
    /**
         Use this method to remove an entity from the database.

         Example:
         ```
         do {
             try let entity: MyEntity = context.create()
             entity.myProperty = "Hello"

             try context.delete(entity)
         } catch {}
         ```

         - Parameter entity: Entity to remove from the database.
         - Throws: StorageKitErrors.Entity.wrongType
     */
    func delete<T: StorageEntityType>(_ entity: T) throws

    /**
         Use this method to remove an array of entities from the database.

         Example:
         ```
         do {
             try let entity: MyEntity = context.create()
             entity.myProperty = "Hello"
             try let entity2: MyEntity = context.create()
             entity.myProperty = "Hello 2"
             try let entity3: MyEntity = context.create()
             entity.myProperty = "Hello 3"

             try context.delete([entity, entity2, entity3])
         } catch {}
         ```

         - Parameter entities: Array of entities to remove from the database.
         - Throws: StorageKitErrors.Entity.wrongType
     */
    func delete<T: StorageEntityType>(_ entities: [T]) throws

    /**
         Use this method to remove all the entities of a specific type from the database.

         Example:
         ```
         do {
             try context.delete(MyEntity.self)
         } catch {}
         ```

         - Parameter entityType: Type of entity to remove from the database.
         - Throws: StorageKitErrors.Entity.wrongType
     */
    func deleteAll<T: StorageEntityType>(_ entityType: T.Type) throws
}
