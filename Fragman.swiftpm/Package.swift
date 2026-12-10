// swift-tools-version: 5.9

// Bu dosya Xcode / Swift Playgrounds tarafından yönetilen bir uygulama paketidir.
// Mac'te: Fragman.swiftpm klasörünü Xcode ile açın.
// iPad'de: Swift Playgrounds ile açın.

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Fragman",
    platforms: [
        .iOS("17.0")
    ],
    products: [
        .iOSApplication(
            name: "Fragman",
            targets: ["AppModule"],
            bundleIdentifier: "com.fragman.hayatimin-fragmani",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .asset("AppIcon"),
            accentColor: .presetColor(.orange),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            capabilities: [
                .photoLibraryAdd(purposeString: "Oluşturduğun fragmanı Fotoğraflar'a kaydedebilmek için.")
            ],
            appCategory: .photography
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "."
        )
    ]
)
