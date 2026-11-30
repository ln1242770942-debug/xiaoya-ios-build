import XCTest
@testable import Xiaoya

final class GradesTests: XCTestCase {

    private func grade(_ score: String, _ credits: Double = 3) -> JwAPI.Grade {
        JwAPI.Grade(id: "x", course: "课", credits: credits, score: score, gpa: 3.0,
                    year: "2023-2024", term: "1", category: "必修", teacher: "", exam: "")
    }

    func testNumericScoreParses() {
        XCTAssertEqual(grade("91").numericScore, 91)
        XCTAssertEqual(grade("59.5").numericScore, 59.5)
    }

    func testLetterScoreIsNil() {
        XCTAssertNil(grade("合格").numericScore)
        XCTAssertNil(grade("优秀").numericScore)
    }

    /// 成绩单分组键：学年 + 学期都要存在
    func testGradeIdentityFields() {
        let g = grade("88")
        XCTAssertEqual(g.year, "2023-2024")
        XCTAssertEqual(g.term, "1")
        XCTAssertEqual(g.credits, 3)
    }
}