@testable import CommonFun
import XCTest

final class CommonFunTests: XCTestCase {
    let timer = TimerService()

    func testTimerWeakDelegates() {
        let exp = expectation(description: "check if timer doesn't hold anything")
        let kId = "_timer_"
        if true { // imitate alloc/dealloc
            let delegate = FakeTimerDelegate()
            timer.subscribe(id: kId, delegate: delegate)
            timer.startTimer(kId, timeout: 0.0001, type: .repeating)
        }
        // wait a little
        delay(0.01) {
            XCTAssertFalse(self.timer.delegates.keys.contains(where: { $0 == kId }))
            XCTAssertFalse(self.timer.timers.keys.contains(where: { $0 == kId }))
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1)
    }

    func testPhoneFormatting() {
        // given
        let kPhone = "71231231212"
        // when
        let kFormatted = kPhone.applyPatternOnNumbers()
        // then
        XCTAssertEqual("+7 123 123-12-12", kFormatted)
    }

    func testPhoneFormattingEmpty() {
        // given
        let kPhone = ""
        // when
        let kFormatted = kPhone.applyPatternOnNumbers()
        // then
        XCTAssertEqual("", kFormatted)
    }

    func testPhoneFormattingNotFullNumber() {
        // given
        let kPhone = "712312312"
        // when
        let kFormatted = kPhone.applyPatternOnNumbers()
        // then
        XCTAssertEqual("+7 123 123-12", kFormatted)
    }

    func testCorrectDecodingWrongHTMLSymbol() {
        // given
        let kWrongHTML = "1&nbsp;тыс.&nbsp"
        let kWrongHTML1 = "1&nbsp;тыс.&nbsp;&nbsp"
        let kWrongHTML2 = "1&nbsp;тыс.&nbsp;&nbsp;&nbsp"
        let kWrongHTML3 = "1#shy;тыс."
        let kWrongHTML4 = "Lorem&nbsp;ipsum<br>dolor&hairsp;sit#shy;amet&#8209;consectetur"
        // when
        let kFormatted = kWrongHTML.stringByDecodingHTMLEntities
        let kFormatted1 = kWrongHTML1.stringByDecodingHTMLEntities
        let kFormatted2 = kWrongHTML2.stringByDecodingHTMLEntities
        let kFormatted3 = kWrongHTML3.stringByDecodingHTMLEntities
        let kFormatted4 = kWrongHTML4.stringByDecodingHTMLEntities
        // then
        XCTAssertEqual("1 тыс.&nbsp", kFormatted)
        XCTAssertEqual("1 тыс. &nbsp", kFormatted1)
        XCTAssertEqual("1 тыс.  &nbsp", kFormatted2)
        XCTAssertEqual("1­тыс.", kFormatted3)
        XCTAssertEqual("Lorem ipsum\ndolor sit­amet‑consectetur", kFormatted4)
    }

    func testMappedDict() {
        // given
        let kDict = ["a": "b", "c": "d"]
        // when
        let trans = kDict.mapped { key, value in (value, key) }
        // then
        XCTAssertEqual("a", trans["b"])
    }

    func testShortHours() {
        // given
        let kTime = 168 * 60 * 60
        // when
        let kFormatted = shortFormatted(time: kTime)
        // then
        XCTAssertEqual("7 \("device.days_many".localized)", kFormatted)
    }

    func testShortMinSecs() {
        // given
        let kTime = 59 * 60
        let kTimeDays = 61 * 60
        // when
        let kFormatted = shortFormatted(time: kTime)
        let kFormattedDays = shortFormatted(time: kTimeDays)
        // then
        XCTAssertEqual("59:00", kFormatted)
        XCTAssertEqual("1 \("device.hours_one".localized)", kFormattedDays)
    }

    func testShortMinutesOnly() {
        // given
        let kTime = 59
        let kTimeSec = 1
        // when
        let kFormatted = shortFormatted(time: kTime)
        let kFormattedSec = shortFormatted(time: kTimeSec)
        // then
        XCTAssertEqual("00:59", kFormatted)
        XCTAssertEqual("00:01", kFormattedSec)
    }

    func testURLresolving() {
        let prefix = "https://www.bork.ru/"
        let eshop = URL(string: "\(prefix)eShop/Grills/g802?shitty_param=1")!
        let resolved = resolveURL(eshop)
        XCTAssert(resolved.asURL(host: prefix) == eshop)
    }
}

// MARK: - helpers

private class FakeTimerDelegate {}

extension FakeTimerDelegate: TimerableDelegate {
    func timerFired(_: String) {}
}
