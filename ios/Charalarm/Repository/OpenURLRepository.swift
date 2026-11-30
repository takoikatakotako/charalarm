import Foundation

struct OpenURLRepository {

    var inqueryURL: URL {
        if let lanuageCode = Locale.current.language.languageCode?.identifier, lanuageCode == "ja" {
            return URL(string: CharalarmInqueryURLForJapanese)!
        } else {
            return URL(string: CharalarmInqueryURLForEnglish)!
        }
    }

    var terms: URL {
        return URL(string: CharalarmTermsURLForJapanese)!
    }

    var privacyPolicy: URL {
        return URL(string: CharalarmPrivacyPolicyURLForJapanese)!
    }
}
