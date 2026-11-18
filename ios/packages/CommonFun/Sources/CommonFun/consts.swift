//
//  consts.swift
//  Bork
//
//  Created by Michael Artuerhof on 24.06.19.
//  Copyright © 2019 Bork. All rights reserved.
//

#if os(iOS) || os(xrOS)
import UIKit
#else
import AppKit
#endif

public enum Const {
    public static let screenOffset: CGFloat = 16
    public static let templateSpacing: CGFloat = 24

    // error codes
    public enum err {
        public static let kNet = -100
        public static let kNetAuth = -101
        public static let fwProcess = -121
        public static let q781 = -131
        public static let fakeError = -141
        // swiftlint:disable nesting
        public enum fields {
            public static let data = "data"
            public static let qrator = "QRATOR"
            public static let tokenExpired = "The token has expired"
            public static let defDescr = "default_description"
            public static let kindOfErr = "error"
        }
    }

    public static let borkLogo = "bork_logo"

    public enum param {
        public static let ext = "intUrl=0"
    }

    public enum phone: String, CaseIterable {
        case aeShorted = "9714"
        case ae = "971"
        case az = "994"
        case am = "374"
        case by = "375"
        case uz = "998"
        case ru = "7"

        public var template: String {
            switch self {
            case .aeShorted:
                return "+### # ### ####"
            case .ae:
                return "+### ## ### ####"
            case .am:
                return "+### ### ### ##"
            case .az:
                return "+### ## ###-##-##"
            case .by:
                return "+### ## ###-##-##"
            case .uz:
                return "+### ## ### ## ##"
            case .ru:
                return "+# ### ###-##-##"
            }
        }

        public var templateWithBrackets: String {
            switch self {
            case .aeShorted:
                return "+### (#) ### ####"
            case .ae:
                return "+### (##) ### ####"
            case .az:
                return "+### (##) ###-##-##"
            case .by:
                return "+### (##) ###-##-##"
            case .uz:
                return "+### (##) ### ## ##"
            case .ru:
                return "+# (###) ###-##-##"
            case .am:
                return "+### (###) ### ##"
            }
        }

        public static func resolve(for phone: String) -> phone {
            let aeShortedPrefixes = ["9712","9714","9716","9717","9719"]
            let n = phone.filter { $0.isNumber }

            if aeShortedPrefixes.contains(where: { n.starts(with: $0) }) {
                return .aeShorted
            }
            return allCases.first { n.starts(with: $0.rawValue) } ?? .ru
        }

        static var anonymousPhones: [String] = [
            "79998887766",
            "78888888888"
        ]

        public static var anonymousPhone: String = {
            let index = Int.random(in: 0..<anonymousPhones.count)
            return anonymousPhones[index]
        }()

        public static func isAnonymous(phone: String) -> Bool {
            anonymousPhones.contains(phone)
        }
    }

    public enum path {
        public static let catalogue = "/catalogue"
        public static let product = catalogue + "/products/"
        public static let category = catalogue + "/categories/"
        public static let basket = Const.ids.basket + "/"
        public static let notifications = basket + "notifications"
        public static let giftCard = "/giftCard/"
        public static let giftCards = "/giftCards/"
        public static let privileges = "/privileges/"
        public static let basketGiftCard = Const.ids.basket + giftCard
        public static let basketGiftCards = Const.ids.basket + giftCards
        public static let basketGiftCardList = Const.ids.basket + "/giftCardList/"
        public static let basketPrivileges = Const.path.eshop + Const.ids.basket + privileges
        public static let order = Const.ids.order + "/"
        public static let payment = Const.ids.payment + "/"
        public static let eshop = "eShop/"
        public static let noPage404 = eshop + "404/"
        public static let geo = "geo/"
        public static let career = "about/career/"
        public static let geoAddress = geo + "geolocate-address/"
        public static let eshopProduct = eshop + "product/"
        public static let cart = eshop + basket
        public static let cartAccessories = cart + "accessories/"
        public static let products = "products/"
        public static let bannerDeliveryOptions = products + "delivery-banner/"
        public static let eshopOrder = eshop + order
        public static let eshopOrderConfirm = eshopOrder + "confirm/"
        public static var lastOrder = eshop + order + "last-order"
        public static var duplicationOrder = eshop + order + "last-order-double/"
        public static let shareCart = "share-cart/"
        public static let purchaiseInfo = eshop + order
        public static let bouquet = eshop + basket + "bouquets/"
        public static let dpRegister = "private/deeplink/register.json"
        public static let kitchen = eshop + "kitchen/"
        public static let consultant = cart + "/consultantQR/"
        public static let userprofile = Const.ids.profile + "/"
        public static let nearestBoutique = Const.ids.user + "/" + Const.ids.profile + "/nearest-boutique/"
        public static let boutiquesList = Const.ids.user + "/distribution/boutiques-list/"
        public static let giftCardID =  "podarochnaya-karta"
        public static let giftCardsID =  "Gift-Cards"
        public static let electroCardID =  "electronic-\(giftCardID)"
        public static let electroCardIDkz = "electronic-podarochnaya-karta-kz"
        public static let electroCardIDby = "electronic-gitt-card-by"
        public static let electroCardIDae = "gift-card-ae"
        public static let electroCard = eshop + giftCardsID + "/\(electroCardID)/"
        public static var user = "user/"
        public static let addresses = "addresses/"
        public static let addressesBook = "addresses-book/"
        public static let address = "address/"
        public static let boutique = "boutique/"
        public static let service = "support/"
        public static let serviceOrders = "ajax/v2/profile/0/getService.json"
        public static let serviceConfirmation = "ajax/v2/profile/0/actConfirmation.json"
        public static let profile = userprofile
        public static let profilePersonalData = userprofile + "personaldata/"
        public static let userOrders = "v2/user/orders/"
        public static let userOrder = "v2/user/order/"
        public static let hideOrder = "hide/"
        public static let userOrderTracking = user + "order-tracking/"
        public static let profileMenu = userprofile + "menu-app/"
        public static var deleteProfile = "auth/disable"
        public static var profileGiftCards = "onedata/user-accounting/privileges/"
        public static var profileOrders = "profile/orders/"
        public static let profileAddresses = profile + "addresses/"
        public static var profileTransferCard = "onedata/user-accounting/privileges/transfer/"
        public static var giftCardPreview = "gift-card/preview/"
        public static var giftCardsTransferDates = "gift-card/transfer/available-dates/"
        public static var giftCardsTheme = "onedata/showcase/gift-cards/theme/"
        public static var deliveryTitle = "delivery/title/"
        public static let infoByPhone = profile + "get-info-by-phone/"
        public static let checkSupply = eshopOrder + "checkSupply/"
        public static let expropriate = eshop + basket + "expropriate/"
        public static let personalData = "support/privacy/#personal-data-consent"
        public static let recommendationRules = "support/privacy/#recomendation"
        public static let agreement = "support/contract_offer/"
        public static let fwDev = "devices/"
        public static let fws = "firmwares"
        public static var giftSupport = "support/gift-cards/"
        public static var certificateSupport = "support/bork-upgrade/"
        public static var howToUseCard = "support/gift-cards/how-to-use/"
        public static var personalizationStickers = "personalization/stickers/"
        public static var badWord = "bad-word/"
        public static var checkPayment = "checkPayment/"
        public static var survey = "survey/"
        public static let depositBalance = "onedata/user-accounting/deposit/"
        public static let depositOperations = "onedata/user-accounting/deposit/history/"
        public static let advAgreement = "onedata/user-accounting/adv-agreement/"
        public static let pdAgreement = "onedata/user-accounting/pd-agreement/"
        public static let onedataOrderging = "onedata/ordering"
        public static let onedataAccounting = "onedata/user-accounting/"
        public static let personalInfo = "person/personal-info/"
        public static let defferedGiftOrder = onedataOrderging + "/" + "deferred-gift/order/"
        public static let selfGiftOrder = onedataOrderging + "/" + "self-gift/order/"
        public static let contactChanging = "person/contact-changing/"
        public static let phone = "phone/"
        public static let email = "email/"
        public static let verifyCode = "verify-code/"
        public static let start = "start/"
        public static let finish = "finish/"
        public static let switchContact = "switch-contact/"
        public static let sendCode = "send-code/"
        public static let read = "read/"
        public static let update = "update/"
        public static let tracking = "tracking/"
        public static var manual = "onedata/showcase/manual/document/read/"
    }

    public enum smartHome {
        public enum path {
            public static let mainScreen = "info-blocks"
            public static let recipes = "recipes"
            public static let to = "to"
            public static let phoneAuth = "phone-confirmation"
            public static let smsAuth = "token"
            public static let verifyToken = "token/verify"
            public static let tags = "tags"
            public static let wishList = "profile/wishlist"
            public static let profile = "profile"
            public static let feedback = "feedback"
            public static let refreshToken = "token/refresh"
            public static let orders = "profile/orders"
            public static let pickup = "support/pickup"
            public static let basket = "eShop/basket"
            public static let fwDev = "devices/"
            public static let fws = "firmwares"
            public static let devs = "devices"
            public static let devices = "profile/devices"
            public static let devClasses = "device-classes"
            public static let dishType = "dish-type"
            public static let filter = "filter"
            public static let wish = "wish"
            public static let collection = "collection"
        }

        public enum dataBase {
            public static let dbInfoBlocsId = "smartHomeInfoBlockId"
            public static let dbRecipeSearchDeviceId = "smartHomeRecipeSearchDeviceId"
            public static let dbRecipeSearchDeviceClassesId = "smartHomeRecipeSearchDeviceClassesId"
            public static let dbRecipeSearchDishTypeId = "smartHomeRecipeSearchDishTypeId"
            public static let cachedUserDevices = "cachedUserDevices"
        }
    }

    public enum settings {
        public static let general = "App-Prefs:root=General"
    }

    public enum ids {
        public static let about = "about"
        public static let tinkoff = "tinkoff"
        public static let nspk = "nspk"
        public static let furniture = "furniture"
        public static let voyage = "voyage"
        public static let interior = "interior"
        public static let accessories = "accessories-"
        public static let limitedProduction = "limited-production"
        public static let bhome = "Bork-Home"
        public static let giftcard = "giftcard"
        public static let landingV830 = "landing_v830"
        public static var recipes4dev = "_dev_recipes_"
        public static var recipeFavorites = "_recipe_favorites_"
        public static var popularRecipes = "_popular_recipes_"
        public static let support = "support"
        public static let profile = "profile"
        public static let search = "search"
        public static let pickup = "pickup"
        public static let user = "user"
        public static let basket = "basket"
        public static let add = "add"
        public static let addIds = "addids"
        public static let addIdsSKU = "id[]"
        public static let shop = "eshop"
        public static let recommendations = "recommendations"
        public static let comparison = "compare"
        public static let manual = "manual"
        public static let recipe = "recipe"
        public static let massage = "massage"
        public static let payment = "payment"
        public static let smartHome = "smarthome"
        public static let undeletable = "udl"
        public static let productV2 = "product_v2"
        public static let to = "to"
        public static let tags = "tags"
        public static let order = "order"
        public static let orders = "orders"
        public static let service = "service"
        public static let consultant = "consultant"
        public static let boutique = "boutique"
        public static let recipeID = "recipeID"
        public static let recipeStep = "recipeStep"
        public static let recipesPath = "recipes"
        public static let recipes = recipesPath + "/"
        public static let wishLists = "wish_list_recipes/"
        public static let giftCard = "gifts-podarochnye-karty"
        public static let kindGiftCard = "giftcard"
        public static let placeholder = "_placeholder_"
        public static let wishList = "wishlist"
        public static let personalization = "personalization"
        public static let personalConsultant = "personal_consultant"
        public static let allowNotification = "allow-notification"
        public static let awards = "awards"
        public static let verifyEmailCode = "verify-email-code"
        public static let basicinInfoModelId = "product_card"
        public static let trackOrder = "track-order"
    }

    public enum appstore {
        public static let own = "id1411917010"
        public static let vrobot = "id6443559306"
        public static let vrobot830 = "id6443562143"
        public static let vrobot850 = "id6443562143"
        public static let borkDevices = "id6479852792"
    }

    public enum apps {
        public static let vrobot = "Bork-v530"
        public static let vrobot830 = "Bork-v830"
        public static let vrobot850 = "Bork-v850"
    }

    public enum digi {
        public static let products = "pageProducts"
        public static let cartItems = "cartItems"
        public static let subtotal = "subtotal"
        public static let searcht = "searchTerm"
        public static let pid = "productId"
        public static let sku = "sku"
        public static let pname = "productName"
        public static let quantity = "quantity"
        public static let price = "price"
    }

    public enum fw {
        public static var update = "FirmwareUpdate"
        public static var updateOK = "true"
        public static var failed = "false"
        public static var timeoutKey = "FirmwareUpdateTimeoutKey"
    }

    public enum GradientSize {
        public static let top: CGFloat = 106.0
        public static let bottom: CGFloat = 70.0
    }

#if os(iOS)
    public enum tabBar {
        public static var hasSmallScreenTabbar: Bool { UIDevice.activeScreen.bounds.height <= 667.0 }
        public static let viewBottomPadding: CGFloat = hasSmallScreenTabbar ? 104 : 133
        public static let height: CGFloat = hasSmallScreenTabbar ? 88 : 108
    }
#endif

    public enum flyingBuyButton {
        public static let bottomPadding: CGFloat = 116
        public static let contentGap: CGFloat = 24
    }

    public enum navBar {
        public static let height: CGFloat = 44
    }

    public enum time {
        public static let maxCookingTime: TimeInterval = 46800
    }

    public enum search {
        public static let historyDisplayingCount: Int = 3
    }

    public enum target {
        public static let virtualReality = "virtual_reality"
    }

    public enum modal {
        public static let voicePersonalization = "voice_personalization"
        public static let personalization = "personalization"
        public static let design = "design"
        public static let preorder = "preorder"
        public static let customOrder = "custom_order"
        public static let notify = "notify"
        public static let subscription = "subscription"
    }
    // swiftlint:enable nesting
}
