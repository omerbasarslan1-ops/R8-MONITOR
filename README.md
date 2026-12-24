# R8 Monitor (Canon EOS R8 — iOS 12.5.8 & iOS 26)

A lightweight, UIKit-based cinema camera monitor inspired by **Ultimate Camera Control**, designed to run from a single codebase on:

- **iPad mini 2 (iOS 12.5.8)** — 4:3 monitor layout, Wi-Fi (CCAPI)
- **iPhone 13 (iOS 26)** — adaptive portrait/widescreen layout, Wi-Fi (CCAPI) or USB discovery (iOS 13+ `ImageCaptureCore`)

## Included Features
- **Live View Monitor** (`POST /ccapi/ver100/shooting/liveview` + `/flip` loop)
- **Record Tally & Timer** (`POST /ccapi/ver100/shooting/control/recbutton`)
- **Real-time Scopes Engine** (optimized for Apple A7 on iPad mini 2):
  - **Zebra Stripes** (adjustable 70–100% IRE threshold)
  - **Luma Waveform Monitor** (0–100 IRE graticule, red highlight clipping)
  - **Luma Histogram**
  - **Focus Peaking** (edge-detect green highlight overlay)
  - **Framing Guides** (`16:9`, `2.39:1`, `3x3` Rule of Thirds, `OFF`)
- **Exposure Controls** (ISO, Shutter Speed, Aperture, White Balance)
- **Built-in Demo Feed** so you can test all scopes and layouts immediately without pairing the camera.

## Important Notes on USB vs Wi-Fi
- **iPad mini 2 (iOS 12.5.8):** Apple introduced `ImageCaptureCore` USB camera-control APIs (`ICCameraDevice` / `requestSendPTPCommand`) in **iOS 13.0**, and Canon's EOS R8 supports CCAPI over **Wi-Fi** (not USB). Use **Wi-Fi (CCAPI)** on the iPad mini 2.
- **iPhone 13 (iOS 26):** Supports Wi-Fi CCAPI out of the box. `USBCameraClient.swift` also includes the `ImageCaptureCore` USB session wrapper (`@available(iOS 13.0, *)`) as the foundation for direct wired Canon PTP commands over a Lightning-to-USB-3 Camera Adapter.

## How to Build the `.ipa` Without a Mac (GitHub Actions + Sideloadly)
1. Create a new repository on **GitHub** (public or private).
2. Extract `R8Monitor-iOS-Project.zip` and upload all files (including the hidden `.github/workflows/build-ipa.yml` folder!) to the root of your repo.
3. Open the **Actions** tab on GitHub.
4. Select **Build Unsigned IPA** and wait for the macOS runner to finish (usually 1–3 minutes).
5. Download the **`R8Monitor-unsigned-ipa`** artifact and unzip it to get `R8Monitor-unsigned.ipa`.
6. Open **Sideloadly**, connect your **iPad mini 2** or **iPhone 13**, drag in `R8Monitor-unsigned.ipa`, enter your Apple ID, and click **Start**.

## Connecting Your Canon EOS R8 (Wi-Fi CCAPI)
1. Enable **CCAPI** on your EOS R8 using Canon's CCAPI Activation Tool on a computer.
2. Turn on Wi-Fi on the EOS R8 and connect your iPad mini 2 / iPhone 13 to the same Wi-Fi network (or the camera's access point).
3. Open **R8 Monitor** -> tap **CONFIG**.
4. Select **Wi-Fi CCAPI**, enter your camera's IP address (default `192.168.1.2`, port `8080`), and tap **Apply**.
5. Put the EOS R8 into Movie mode to use the Record button.
