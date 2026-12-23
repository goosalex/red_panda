# Marketing art

- `mascot/red_panda_happy.png`: the mascot (transparent).
- `mascot/red_panda_sleeping.png`, `red_panda_sleeping_wide.png`: sleeping variant (and a wide one for banners), made from it by `tool/store_art/make_sleeping.py`.
- `mascot/red_panda_cheer.mp4`, `red_panda_wake.mp4`: the mascot cheering, and falling asleep (used backwards as the wake-up), on a plain blue backdrop (image-to-video, both from the same first frame). `python tool/panda_art/make_cheer.py` (needs numpy, pillow, opencv-python) keys the backdrop out and writes the in-app clips `assets/panda/cheer.webp` and `wake.webp`.
- `app_store/icon/`: 1024×1024 App Store icon candidates (RGB, no alpha).
- `app_store/banner/`: sleeping-panda banners without text for in-app events: 1920×1080 event card, 3840×2160, 1080×1920 details page (not committed).
- `app_store/<lang>/<device>/NN_<screen>.png`: screenshots for App Store Connect (not committed, about 120 MB: rebuild them).
  - `iphone_6.3`: 1206×2622 (the required iPhone set: Dynamic Island, medium display)
  - `iphone_6.9`: 1320×2868
  - `iphone_6.5`: 1284×2778
  - `ipad_13`: 2064×2752 (no Action Button on the iPad slides)

Rebuild (needs numpy and pillow; text is drawn by Swift/Core Text):

```sh
pip install numpy pillow
python tool/store_art/make_sleeping.py
python tool/store_art/make_store_art.py      # STORE_LANGS=en,ja to limit
```

The widget/control cards come from `assets/quick_capture/*.png` (720 px wide, English only).
