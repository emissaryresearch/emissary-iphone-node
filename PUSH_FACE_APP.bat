@echo off
cd /d "%~dp0"
echo ============================================================
echo  EMISSARY Face app - push to GitHub (builds the app)
echo ============================================================
git add EmissaryFace/FaceApp.swift project.yml .github/workflows/build-ios.yml PUSH_FACE_APP.bat
git commit -m "Add EMISSARY Face app (full-screen face, native voice and ears)"
git push
echo.
echo  Next: wait for the green check on GitHub Actions, download the
echo  EmissaryFace-ipa artifact, unzip it, and install EmissaryFace.ipa
echo  with AltStore (same as the Node app).
pause
