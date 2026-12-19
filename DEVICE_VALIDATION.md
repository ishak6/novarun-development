# NovaRun Physical Android Device Validation

This checklist covers device-only release gates that Android Emulator CI cannot establish. Use a trusted device and trusted ZIP projects only. NovaRun executes Node code with the app's UID and permissions; it is not a hostile-code sandbox.

## Test build

- PR candidate: [Run #431](https://github.com/ishak6/novarun-development/actions/runs/50299645045) — commit `f24e3539bd07e64cd0e20b1f973ec60fbb1fb3ec`, branch `runtime/serialize-python-interpreter-mainline`.
- Debug APK artifact: [Download from Actions](https://github.com/ishak6/novarun-development/actions/runs/50299645045/artifacts/17227567072).
- Run #431 Build Debug APK and Android Emulator runtime jobs both completed successfully. The runtime instrumentation report states **8/8 tests passed**. The deterministic Python two-project concurrency regression test is included.
- Build CI verified the packaged Node.js ABIs and native dependencies, 16 KB ELF LOAD alignment for `arm64-v8a` and `x86_64`, and APK zip alignment. The emulator job verified the x86_64 runtime and supplied ZIP fixtures; it does not establish arm64 physical-device behavior.
- Actions artifact ZIP SHA-256: `71f8b4b7e019c23e293ae8a1d94782f8f972ae574267717d5f0746c5d0c65aba`. This digest identifies the downloaded artifact archive, not the APK file inside it.
- Runtime report artifact: [Download from Actions](https://github.com/ishak6/novarun-development/actions/runs/50299645045/artifacts/17228736326).
- Emulator screenshot artifact: [Download from Actions](https://github.com/ishak6/novarun-development/actions/runs/50299645045/artifacts/17228261725).
- Main-branch candidate remains [Run #426](https://github.com/ishak6/novarun-development/actions/runs/47109474513); Run #431 is a PR build and must not be described as a main-branch release.

Run #431 artifacts are time-limited Actions artifacts. Verify the downloaded APK locally before installation; physical arm64 device validation remains outstanding.

## A. Install and record device details

1. Download the APK from the Run #431 Actions artifact link above.
2. Install it using Android's package installer. If signature mismatch is shown, stop; back up app data before considering uninstall/reinstall.
3. Record: phone model, Android version, CPU ABI (arm64-v8a expected for most current phones), NovaRun version and install result.
4. Grant only permissions required for the test. Do not grant unrelated accessibility, device-admin or special access.

## B. ZIP import and static preview

1. Import the trusted `clothing_store_nokshi_v1.5.3_professional.zip` project.
2. Confirm import completes without path traversal, duplicate-path or extraction error.
3. Open Preview.
4. Check storefront HTML, CSS, images and JavaScript assets; navigate between available storefront pages.
5. Close Preview, reopen it, and confirm it remains usable.

Expected: project imports and static storefront renders without a blank page or missing assets. Import must not automatically execute Node scripts, package lifecycle hooks or install dependencies.

## C. Node.js backend lifecycle (manual Start only)

1. Select the imported project and set the backend port to `3000`.
2. Tap Start explicitly. Confirm the ongoing NovaRun Node notification appears with a Stop action.
3. On the same phone, open `http://127.0.0.1:3000/healthz`.
4. Confirm the health response is successful and the storefront endpoint responds.
5. Tap Stop in NovaRun and also test the notification Stop action.
6. Confirm the endpoint no longer accepts a new connection.
7. Start again and confirm the service can restart after the previous Node process exited.
8. Background NovaRun for at least 5 minutes while the foreground notification is present; return and confirm status is accurate.

Expected: no false RUNNING state, no repeated startup-redelivery loop, logs remain bounded, and Stop ends the backend. Node.js Mobile does not support every desktop Node API (including child_process/cluster); do not treat a failure in those APIs as a general Node compatibility pass.

## D. Local Hosting and HTTPS/TLS LAN

1. Start Local Hosting with LAN sharing disabled first. Open the displayed localhost URL from NovaRun.
2. Stop the service and confirm the localhost endpoint closes.
3. Enable LAN HTTPS only on a trusted private Wi-Fi/hotspot. Keep LAN authentication enabled.
4. Start the server and record the displayed LAN URL, port and SHA-256 certificate fingerprint.
5. On a second device connected to the same network, open the LAN URL and complete authentication.
6. Compare the certificate fingerprint with NovaRun's displayed P-256 ECDSA fingerprint before accepting/trusting the self-signed certificate. It differs from the older RSA identity; verify the new value.
7. Confirm the selected static project preview is served over HTTPS.
8. Stop the server and confirm the second device can no longer load the page.

Important: the current Node backend binds to loopback. LAN HTTPS serves the selected static preview; this test does not establish LAN reverse-proxy access to the Node backend.

## E. Report results

For each section mark PASS, FAIL or BLOCKED. Include the exact step, expected vs actual behavior, phone model, Android version and ABI. Attach screenshots or sanitized Logcat only; remove passwords, setup tokens, private project data and any authentication headers.

Do not report Emulator CI as physical-device acceptance. A successful device run should be recorded separately from CI.
