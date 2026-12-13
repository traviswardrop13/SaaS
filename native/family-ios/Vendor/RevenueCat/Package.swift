// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "RevenueCat", defaultLocalization: "en",
    platforms: [.macOS(.v13), .iOS(.v15)],
    products: [.library(name: "RevenueCat", targets: ["RevenueCat"])],
    targets: [.target(name: "RevenueCat", path: "Sources",
        exclude: ["Info.plist", "LocalReceiptParsing/ReceiptParser-only-files"],
        resources: [.copy("PrivacyInfo.xcprivacy")])])
