//
// Bork Recipes
// Copyright © 2021 Bork. All rights reserved.
//

import Foundation

public extension String {
    /// Корректное отображение формы множественного числа
    static func choosePluralForm(byNumber: Int, one: String, two: String, many: String) -> String {
        var result = many
        let number = byNumber % 100

        if number < 10 || number >= 20 {
            if number % 10 == 1 {
                result = one
            }
            if number % 10 > 1, number % 10 < 5 {
                result = two
            }
        }
        return result
    }
}
