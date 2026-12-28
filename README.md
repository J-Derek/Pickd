<a id="readme-top"></a>

<!-- PROJECT SHIELDS -->
<div align="center">
  <img src="https://img.shields.io/github/stars/J-Derek/pickd?style=for-the-badge&color=yellow" alt="Stars" />
  <img src="https://img.shields.io/github/forks/J-Derek/pickd?style=for-the-badge&color=orange" alt="Forks" />
  <img src="https://img.shields.io/github/issues/J-Derek/pickd?style=for-the-badge&color=red" alt="Issues" />
  <img src="https://img.shields.io/github/license/J-Derek/pickd?style=for-the-badge&color=blue" alt="License" />
</div>

<!-- PROJECT LOGO -->
<br />
<div align="center">
  <a href="https://github.com/J-Derek/pickd">
    <img src="assets/images/pickd_logo_enhanced.jpg" alt="Pickd Logo" width="200" style="border-radius: 20px;"/>
  </a>

  <h3 align="center">Pickd</h3>

  <p align="center">
    <strong>Stop scrolling. Start watching.</strong>
    <br />
    A premium, mood-based movie discovery app that curates personalized recommendations tailored precisely to your current vibe.
    <br />
    <br />
    <a href="https://github.com/J-Derek/pickd/releases"><strong>Download APK »</strong></a>
    <br />
    <br />
    <a href="https://github.com/J-Derek/pickd/issues">Report Bug</a>
    ·
    <a href="https://github.com/J-Derek/pickd/issues">Request Feature</a>
  </p>
</div>

---

<!-- TABLE OF CONTENTS -->
<details>
  <summary>Table of Contents</summary>
  <ol>
    <li>
      <a href="#about-the-project">About The Project</a>
      <ul>
        <li><a href="#app-preview">App Preview</a></li>
        <li><a href="#built-with">Built With</a></li>
      </ul>
    </li>
    <li>
      <a href="#getting-started">Getting Started</a>
      <ul>
        <li><a href="#for-users">For Users</a></li>
        <li><a href="#for-developers-running-locally">For Developers (Running Locally)</a></li>
      </ul>
    </li>
    <li><a href="#features--usage">Features & Usage</a></li>
    <li><a href="#architecture">Architecture</a></li>
    <li><a href="#roadmap">Roadmap</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#acknowledgments">Acknowledgments</a></li>
  </ol>
</details>

---

<!-- ABOUT THE PROJECT -->
## About The Project

Endless scrolling on streaming platforms is broken. **Pickd** fixes this by instantly curating movies and TV shows based entirely on your **current mood** and **vibe**. Using a fluid, Tinder-style swipe interface, you make split-second decisions without overthinking, saving them instantly to a cross-device synced watchlist.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

### App Preview

| Onboarding | Swipe Deck | Movie Detail |
|:---:|:---:|:---:|
| ![Onboarding](assets/screenshots/03_pick3.png) | ![Swipe Deck](assets/screenshots/04_swipe_deck.png) | ![Movie Detail](assets/screenshots/05_movie_detail.png) |

| Mood Selection | Search | Watchlist |
|:---:|:---:|:---:|
| ![Mood Selection](assets/screenshots/02_mood_selection.png) | ![Search](assets/screenshots/06_search.png) | ![Watchlist](assets/screenshots/07_watchlist.png) |

<p align="right">(<a href="#readme-top">back to top</a>)</p>

### Built With

This project is built using modern frameworks and robust backend services.

* <img src="https://img.shields.io/badge/Flutter-%2302569B.svg?style=for-the-badge&logo=Flutter&logoColor=white" alt="Flutter" />
* <img src="https://img.shields.io/badge/Dart-%230175C2.svg?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" />
* <img src="https://img.shields.io/badge/Supabase-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white" alt="Supabase" />
* <img src="https://img.shields.io/badge/TMDB%20API-01B4E4?style=for-the-badge&logo=themoviedb&logoColor=white" alt="TMDB API" />

<p align="right">(<a href="#readme-top">back to top</a>)</p>

---

<!-- GETTING STARTED -->
## Getting Started

### For Users

Want to test it out right now without touching any code?
1. Head over to the [Releases Tab](https://github.com/J-Derek/pickd/releases).
2. Download the latest `app-release.apk`.
3. Install it directly on your Android device and start swiping!

### For Developers (Running Locally)

To get a local copy up and running, follow these simple steps.

#### Prerequisites

Make sure you have the following installed on your machine:
* [Flutter SDK](https://docs.flutter.dev/get-started/install) (v3.0.0 or higher)
* [Dart SDK](https://dart.dev/get-dart)
* A TMDB API Read Access Token from [The Movie Database](https://www.themoviedb.org/documentation/api)
* A [Supabase](https://supabase.com/) project

#### Installation

1. **Clone the repo**
   ```sh
   git clone https://github.com/J-Derek/pickd.git
   ```
2. **Navigate into the directory**
   ```sh
   cd pickd
   ```
3. **Install Flutter packages**
   ```sh
   flutter pub get
   ```
4. **Run the App with `--dart-define`**
   Put your TMDB read access token in `scripts/keys.local.json`, which Git ignores:
   ```json
   { "TMDB_TOKEN": "your_tmdb_read_access_token_here" }
   ```
   Then pass the keys at build/run time (no `.env` file or `build_runner` step required):
   ```sh
   flutter run \
     --dart-define-from-file=scripts/keys.local.json \
     --dart-define=SUPABASE_URL=your_supabase_url_here \
     --dart-define=SUPABASE_ANON_KEY=your_supabase_anon_key_here
   ```
5. **Analyze, Test, and Build Release APK**
   ```sh
   flutter analyze
   flutter test
   flutter build apk --release \
     --dart-define-from-file=scripts/keys.local.json \
     --dart-define=SUPABASE_URL=your_supabase_url_here \
     --dart-define=SUPABASE_ANON_KEY=your_supabase_anon_key_here
   ```

<p align="right">(<a href="#readme-top">back to top</a>)</p>

---

<!-- USAGE EXAMPLES -->
## Features & Usage

### How to Use Pickd

1. **Onboarding:** Pick your mood and Top 3 favourites (movies or TV shows) to seed your first deck.
2. **Discover Deck:**
   - **Save (swipe right):** Adds a title to your Watchlist and tunes future picks toward similar films and shows.
   - **Skip (swipe left):** Moves past a title without saving it.
   - **Seen it:** Marks a title as watched so it moves to your Watched vault and stays out of your deck.
   - **Undo:** Brings back the last card you swiped or marked seen.
   - **Filters:** Tap the Filters button at the top of Discover to choose All, Movies or TV, Hidden gems, mood, country and streaming services, about 90 minutes, and films from 1990 and older.
3. **Details & Trailers:** Tap any poster for synopsis, Director/Creator, circular Cast row, Where to Watch providers, and in-app **Trailers & Clips** with landscape fullscreen rotation and PiP support.
4. **Search & Hidden Gems:** Use multi-search with offline error recovery, or turn on **Hidden gems** in Filters for lesser-known picks outside mainstream blockbusters.
5. **Profile & Taste Engine:** Pickd uses a deterministic points-based taste engine that adapts as your swipes evolve (no black-box ML). Open **Profile** for `Swipe history`, the in-app **How Pickd works** guide, `Reset recommendations`, and optional Supabase account sync.

| Feature | Description |
| :--- | :--- |
| **Mood-Based Engine** | Select your current vibe and let Pickd build a curated deck tuned to your mood and recent swipes. |
| **Fluid Swipe Controls** | Save, Skip, Seen it, and Undo controls with responsive card gestures. |
| **Cinema Darkroom UI** | High-contrast dark interface with minimal motion and focused typography. |
| **Cross-Device Sync** | Powered by **Supabase**. Your watchlist, watched vault, and swipe history sync across devices when signed in. |
| **Offline Caching** | Powered by **Hive**. Keeps your profile, lists, and cached results fast even on weak networks. |

<p align="right">(<a href="#readme-top">back to top</a>)</p>

---

<!-- ARCHITECTURE -->
## Architecture

Pickd is built with a feature-first, scalable domain architecture:

```mermaid
graph TB
    subgraph Frontend [Flutter App]
        UI[UI Layer]
        State[State Management - Riverpod]
        Local[Local Cache - Hive]
    end
    
    subgraph Backend [Backend Services]
        Supa[Supabase]
        TMDB[TMDB API]
    end
    
    UI --> State
    State --> Local
    State --> Supa
    State --> TMDB
```

<p align="right">(<a href="#readme-top">back to top</a>)</p>

---

<!-- ROADMAP -->
## Roadmap

- [x] Mood-based swiping engine
- [x] TV Series support with season/episode browser  
- [x] Hidden Gems filter
- [x] Cross-device sync via Supabase
- [ ] Multiplayer swiping rooms (watch with friends)
- [ ] Streaming provider deep links (Netflix, Prime, Disney+)
- [ ] iOS release

See the [open issues](https://github.com/J-Derek/pickd/issues) for a full list of proposed features (and known issues).

<p align="right">(<a href="#readme-top">back to top</a>)</p>

---

<!-- CONTRIBUTING -->
## Contributing

Contributions are what make the open source community such an amazing place to learn, inspire, and create. Any contributions you make are **greatly appreciated**.

If you have a suggestion that would make this better, please fork the repo and create a pull request. You can also simply open an issue with the tag "enhancement".

1. Fork the Project
2. Create your Feature Branch (`git checkout -b feature/AmazingFeature`)
3. Commit your Changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the Branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

<p align="right">(<a href="#readme-top">back to top</a>)</p>

---

<!-- LICENSE -->
## License

Distributed under the MIT License. See `LICENSE` for more information.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

---

<!-- ACKNOWLEDGMENTS -->
## Acknowledgments

* [The Movie Database (TMDB)](https://www.themoviedb.org/) for their incredible, comprehensive movie and TV API.
* [Flutter Card Swiper](https://pub.dev/packages/flutter_card_swiper) for the buttery-smooth tinder card physics.
* [Othneil Drew's README Template](https://github.com/othneildrew/Best-README-Template) for the structured documentation inspiration.

<p align="right">(<a href="#readme-top">back to top</a>)</p>
