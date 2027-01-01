# Options of every local Debug `xcodebuild` call. Source this file from the root of the repository.

project=(-project Solvr.xcodeproj -scheme Solvr -destination 'platform=macOS')
signing=(CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_STYLE=Automatic)
