# ⚡ Gearix — Powering Your Setup

> **Windows 11 transfer/setup:** follow [README_WINDOWS_SETUP.md](README_WINDOWS_SETUP.md) for prerequisites, local secrets, isolated SQL migrations, launch scripts and verification.


<div align="center">

  <img src="assets/images/gearix_logo.png" alt="Gearix Logo" width="128" height="128" />

  <h3>Next-Generation Computer Hardware & Gaming Marketplace</h3>
  <p>A flagship cross-platform Flutter application engineered for PC enthusiasts, custom rig builders, and gamers.</p>

  <p>
    <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" /></a>
    <a href="https://dart.dev"><img src="https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white" alt="Dart" /></a>
    <a href="https://github.com/Mohammed-Emad2004/Gearix/actions"><img src="https://img.shields.io/badge/Tests-Run%20verify.ps1-blue" alt="Tests" /></a>
    <a href="https://github.com/Mohammed-Emad2004/Gearix/blob/main/LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License" /></a>
    <img src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Web-4CAF50" alt="Platforms" />
    <img src="https://img.shields.io/badge/Style-Strict%20Lints%20%26%20Zero%20Warnings-success" alt="Code Quality" />
  </p>

</div>

---

## 🌟 Overview

**Gearix** is a state-of-the-art e-commerce application crafted in Flutter, delivering a hyper-fluid, cyber-hardware shopping experience. Designed with a custom electric-blue neon visual language and tactile mechanical physics, Gearix brings high-end PC parts—ranging from flagship GPUs and processors to mechanical keyboards and curved OLED monitors—to tech enthusiasts with unmatched performance, responsiveness, and aesthetic polish.

---

## ✨ Flagship Features

### ⚡ 1. Cinematic Opening & Splash Experience
- **Cold Boot Only**: Triggers only on clean startup, respecting warm resumes and hot reloads.
- **Circuit Line Visualizer**: Custom `CustomPainter` rendering electric-blue circuit traces converging to the core.
- **Ambient Electric Glow**: Dual-layer radial blur backdrop with pulsing neon energy.
- **Accessible & Fast**: Includes immediate tap-to-skip support and complete `reduceMotion` / `disableAnimations` accessibility compliance.

### 🎨 2. Bespoke Design System & Theming
- **Cyber Hardware Aesthetic**: Electric cyan (`#00D8FF`), deep navy (`#070B14`), and high-contrast accents.
- **Gearix Geometric Cut Shapes**: Angular cut-corner borders (`GearixCutBorder`) on cards, chips, badges, and buttons.
- **Dynamic Theming**: True 3-mode theme system (**Dark Mode**, **Light Mode**, and **System Default**) with animated transitions and persistent storage.

### 🚀 3. Fluid Motion & Micro-Interactions
- **Product Hero Transitions**: Seamless shared-element animation gliding product artwork from catalog cards into the detail view.
- **Tactile Feedback**: Spring physics, interactive hover states for Web/Desktop, press scale feedback, and animated heart toggles.
- **Directional Checkout Transitions**: Smart stepper slide animations tracking navigation direction (forward vs. backward).
- **Celebration Success Sequence**: Custom particle confetti and blooming checkmark animation on order completion.

### 🛒 4. Complete E-Commerce Cycle
- **Dynamic Hardware Catalog**: Browse GPUs, Processors, Motherboards, RAM, Storage, Monitors, and Accessories.
- **Multi-Faceted Filters & Instant Search**: Filter by brand, category, in-stock status, and price range with instant sorting (Featured, Price: Low to High, Price: High to Low, Top Rated).
- **Multi-Angle Gallery**: Interactive hardware views including **Front View**, **Isometric Angle**, and **Ports & I/O Overview**.
- **Interactive Reviews**: Comprehensive rating breakdown with customer feedback and verified buyer badges.
- **Persistent Cart & Wishlist**: Real-time hydration with `SharedPreferences`, quantity controls, and out-of-stock guards.
- **Promo Code Engine**: Apply vouchers (e.g. `GEARIX10`) with immediate visual feedback and subtotal re-calculation.
- **Localized Egyptian Checkout**: Complete shipping across Egyptian governorates (Cairo, Giza, Alexandria, etc.) with standard and express delivery tiers.
- **Multi-Method Payment Gateway**: Cash on Delivery, Credit/Debit Cards, Mobile Wallets (Vodafone Cash, Orange, Etisalat), InstaPay, and NBE Installments.

### ⏳ 5. Premium Loading & Resilience
- **Branded GearixLoader**: Lightweight custom-painted neon circular spinner with smooth fading trails.
- **Shimmer Skeletons**: Tailored placeholder skeletons for catalog cards, product detail pages, and cart item lists.
- **Robust Error & Empty States**: Dedicated offline / retry screens and interactive empty wishlist & cart prompts.

### 📱 6. Responsive & Cross-Platform
- Fully adaptive layouts supporting **Mobile** (320px+), **Landscape Phones** (844px), **Tablets** (1024px), **Desktop & Web** (1440px+).
- Custom desktop-friendly scrollbars, pointer device support, and keyboard overlap handling.

---

## 🛠️ Architecture & Tech Stack

```
Gearix Architecture
├── Presentation Layer (Screens & Widgets)
│   ├── Cinematic Splash & Onboarding
│   ├── Catalog, Filters, Search & Reviews
│   ├── Cart, Stepper Checkout & Confirmation
│   └── Account, Addresses, Orders & Settings
├── Design System & Theming
│   ├── DesignTokens (Breakpoints, Spacing, Durations, Curves)
│   ├── AppTheme (Light & Dark cyber palette)
│   └── GearixShapes (Cut-corner borders & clippers)
├── State & Domain Layer
│   ├── AppStore (ChangeNotifier with SharedPreferences hydration)
│   ├── Models (Product, CartLine, Order, Review)
│   └── Mock Repositories (Hardware catalog & reviews)
└── Quality Assurance & Testing
    ├── Unit Tests (Cart math, promo codes, favorite toggling)
    ├── Widget Tests (Navigation, Splash, Reduced motion)
    └── Responsive Smoke Tests (4 form factors: 320px to 1440px)
```

- **Framework**: [Flutter](https://flutter.dev) (Channel stable, ^3.13.1+)
- **Language**: [Dart](https://dart.dev) (^3.13.1+)
- **State Management**: Reactive `ChangeNotifier` store pattern with automated local disk hydration.
- **Typography**: Custom `GearixSans` typography system.
- **Zero Third-Party Bloat**: Built purely with native Flutter primitives and `shared_preferences` for ultimate performance and 60 FPS fluidity.

---

## 📂 Project Structure

```bash
lib/
├── app.dart                    # App root, ThemeProvider & Route generator
├── main.dart                   # Application cold-start entrypoint
├── data/
│   ├── mock_products.dart      # Curated PC hardware catalog
│   └── mock_reviews.dart       # Customer hardware reviews
├── models/
│   ├── cart_line.dart          # Cart item model
│   ├── product.dart            # Product, category, and filter models
│   └── review.dart             # Rating and review models
├── navigation/
│   ├── app_routes.dart         # Route string definitions
│   └── main_navigation.dart    # Shell navigation router
├── screens/
│   ├── splash_screen.dart      # Cinematic electric-blue splash
│   ├── welcome/                # Onboarding workflow
│   ├── auth/                   # Sign in, Sign up, Forgot/Reset password
│   ├── home/                   # Hero banners, categories & featured hardware
│   ├── catalog/                # Catalog, search, filters & product details
│   ├── cart/                   # Cart line items & promo code engine
│   ├── checkout/               # 3-step checkout & celebration confirmation
│   ├── orders/                 # Order history & detail views
│   ├── account/                # User profile, about & contact screens
│   └── settings/               # Theme & application preferences
├── theme/
│   ├── app_theme.dart          # Dark/Light theme data & color schemes
│   ├── design_tokens.dart      # Motion, breakpoints, and spacing tokens
│   └── gearix_shapes.dart      # Custom cut-corner borders & clippers
└── widgets/
    ├── app_chrome.dart         # Curved headers & animated bottom navigation
    ├── gearix_loaders.dart     # Shimmer skeletons, loaders & animated buttons
    └── catalog/                # Product cards, artwork visualizers & reviews
```

---

## 🚀 Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.47.0`)
- [Dart SDK](https://dart.dev/get-dart) (`>= 3.13.1`)
- Git

### Installation

1. **Clone the repository:**
   ```bash
   git clone https://github.com/Mohammed-Emad2004/Gearix.git
   cd Gearix
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Run the application:**
   ```bash
   # Run on connected device or emulator
   flutter run

   # Or launch on Chrome
   flutter run -d chrome
   ```

---

## 🧪 Quality Assurance & Tests

Gearix enforces strict code quality with zero analyzer warnings and comprehensive automated tests covering routing, accessibility, animations, and multi-breakpoint responsiveness.

```bash
# Run static analysis
flutter analyze

# Run all 61 automated tests
flutter test

# Format code
dart format .
```

### Test Coverage Highlights
- ✅ **61/61 Tests Passing**: Full unit, widget, and integration coverage.
- ✅ **Responsive Viewports**: Automated smoke tests across Mobile (`320x568`), Mobile Landscape (`844x390`), Tablet (`1024x768`), and Desktop/Web (`1440x900`).
- ✅ **Theme Integrity**: Automated verification of all 18+ routes under both Dark and Light themes.
- ✅ **Accessibility**: Verified reduced motion and semantics support.

---

## 📸 Promo Codes to Test
Experience the checkout promo engine with these codes:
- `GEARIX10` — 10% Discount on your hardware order
- `SETUP2026` — EGP 500 Discount on setup bundles

---

## 👤 Author

**Mohammed Emad**
- GitHub: [@Mohammed-Emad2004](https://github.com/Mohammed-Emad2004)
- Email: [mohammmedemadhamdy142@gmail.com](mailto:mohammmedemadhamdy142@gmail.com)

---

## 📄 License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
