# AGENTS.md

## Release

Releases are built by `.github/workflows/release.yml`, triggered by pushing a tag.

1. Bump `MARKETING_VERSION` in `Editjiro.xcodeproj/project.pbxproj`, commit and push to `main`. (CI overrides it with the tag, but this keeps local builds in sync.)
2. Tag and push. The tag is plain `MAJOR.MINOR` with no `v` prefix; other formats don't trigger the workflow.
   ```sh
   git tag X.Y && git push origin X.Y
   ```
3. Wait for the workflow (`gh run watch`). It signs with Developer ID, notarizes, staples, and attaches `Editjiro.zip` to a **draft** GitHub Release.
4. Check the downloaded zip:
   ```sh
   spctl -a -vv Editjiro.app          # source=Notarized Developer ID
   xcrun stapler validate Editjiro.app
   ```
5. Add release notes (in English) above the generated changelog, then publish: `gh release edit X.Y --draft=false --latest`. The download button on the website points to `releases/latest`, so it updates at this point.

Required repository secrets: `BUILD_CERTIFICATE_BASE64`, `P12_PASSWORD`, `KEYCHAIN_PASSWORD`, `APPLE_ID`, `APPLE_APP_PASSWORD`, `APPLE_TEAM_ID` (`4GERXBURZN`).
