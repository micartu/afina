@testable import Caching
import XCTest

final class CachingTests: XCTestCase {
    func testUserCreation() throws {
        // given
        let exp = expectation(description: "creating a user")
        let storage = Caching.Module.initializeInMemory()

        // when
        storage.performBackgroundTask { ctx in
            let login = "vasya-\(Int.random(in: 1 ..< 10))"
            guard let ctx = ctx else { XCTFail("NO CONTEXT!"); return }
            do {
                if let usr: CUserEntity = try ctx.create() {
                    usr.id = login
                    usr.phone = login
                    usr.name = login
                    try ctx.addOrUpdate(usr)
                }
            } catch {
                print("error in storage: while creating user: '\(login)' > \(error)")
            }
            try? ctx.fetch { (result: [CUserEntity]?) in
                if let usr = result?.first {
                    // then
                    XCTAssertEqual(usr.name, login)
                    exp.fulfill()
                }
            }
        }
        wait(for: [exp], timeout: 1)
    }

    func testUserCreation_directFetch() throws {
        // given
        let storage = Caching.Module.initializeInMemory()

        // when
        guard let ctx = storage.mainContext else {
            XCTFail("no main context!")
            return
        }
        let login = "vasya-\(Int.random(in: 1 ..< 10))"
        do {
            if let usr: CUserEntity = try ctx.create() {
                usr.id = login
                usr.phone = login
                usr.name = login
                try ctx.addOrUpdate(usr)
            }
        } catch {
            print("error in storage: while creating user: '\(login)' > \(error)")
        }
        let result: [CUserEntity]? = try? ctx.directFetch()
        if let usr = result?.first {
            // then
            XCTAssertEqual(usr.name, login)
        } else {
            XCTFail("NO RESULT!")
        }
    }

    func testCaching_jsonObjectCreation() throws {
        // given
        let exp = expectation(description: "creating a json object")
        let storage = Caching.Module.initializeInMemory()

        // when and then
        storage.performBackgroundTask { ctx in
            guard let ctx = ctx else { XCTFail("NO CONTEXT!"); return }
            let kCount = 3
            let json = "{\"data\": \"fun\"}"
            for ind in 0 ..< kCount {
                do {
                    var objs = [CJSONEntity]()
                    if let obj: CJSONEntity = try ctx.create() {
                        obj.id = "\(ind)"
                        obj.json = json.data(using: .utf8)
                        obj.date = Date()
                        objs.append(obj)
                    }
                    try ctx.addOrUpdate(objs)
                } catch {
                    print("error in storage: while creating a json object: '\(ind)' > \(error)")
                }
            }
            let idToFetch = "\(kCount / 2)"
            try? ctx.fetch(
                predicate: NSPredicate(format: "id == [n] %@", idToFetch),
                sortDescriptors: [SortDescriptor(key: "date")]
            ) { (res: [CJSONEntity]?) in
                // we can fetch on the background thread
                XCTAssertNotEqual(Thread.current, Thread.main)
                XCTAssertNotNil(res?.first)
                // next check if faulted data can be expanded here
                if let obj = res?.first {
                    XCTAssertEqual(idToFetch, obj.id)
                }
                try? ctx.fetch { (result: [CJSONEntity]?) in
                    // then
                    if let result = result {
                        XCTAssertEqual(kCount, result.count)
                    }
                    exp.fulfill()
                }
            }
        }
        wait(for: [exp], timeout: 1)
    }

    struct SampleContent: Codable {
        let name: String
    }

    struct SampleData: Codable {
        let id: UUID
        let content: SampleContent
    }

    func testCaching_jsonObjectCreationAndDeEncoding() throws {
        // given
        let exp = expectation(description: "encoding/decoding a json object + storing/retrieving it")
        let storage = Caching.Module.initializeInMemory()
        let kName = "ShittyName"
        let kData = SampleData(id: UUID(), content: SampleContent(name: kName))

        // when
        let kCount = 4
        let gr = DispatchGroup()
        for ind in 0 ..< kCount {
            gr.enter()
            storage.set(data: kData, for: "\(ind)") {
                gr.leave()
            }
        }

        // then
        gr.notify(queue: .main) {
            let idToFetch = "\(kCount / 2)"
            storage.get(for: idToFetch) { (candidate: SampleData?) in
                XCTAssertEqual(kData.id, candidate?.id)
                XCTAssertEqual(kData.content.name, candidate?.content.name)
                exp.fulfill()
            }
        }
        wait(for: [exp], timeout: 1)
    }
}
