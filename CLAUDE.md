# Cozy Diorama

## Releasing on itch.io

Not done yet. Check every item before the first upload.

### Web build
- Godot 4 exports to the web only with the Compatibility renderer (`rendering/renderer/rendering_method="gl_compatibility"`). Forward+ and Mobile won't run in a browser.
- The Web export preset has **Thread Support off**. Keep it off. The build then doesn't need SharedArrayBuffer or cross-origin isolation, so it runs on itch.io and GitHub Pages without header tricks. If threads are ever turned on, tick itch.io's "SharedArrayBuffer support" box on the upload, and expect some browsers to still refuse.
- Godot 4 can't export C# projects to the web. Keep the project GDScript-only and don't enable .NET.
- The export path is `build/web/index.html`. itch.io wants a zip with `index.html` at its root, not inside a folder.
- On the itch.io upload, tick "This file will be played in the browser", set the viewport size to match the project, turn on the fullscreen button, and tick "Mobile friendly" if touch works.
- Browsers block audio until the first click or tap. Don't rely on sound playing before the player has touched anything.
- `user://` in a browser is IndexedDB for that site and browser. Saves survive reloads but not a cleared cache or a switch to another browser, and itch.io serves the game from its own domain, so saves aren't shared with a GitHub Pages copy.
- Test the exported build in Chrome and Firefox, and on a tablet, before uploading. The editor preview isn't the same thing.

### Android APK
- Sign every release with the same keystore. Android refuses to install an update over an APK signed with a different key, and Godot's default debug keystore is different on every machine, so a build from another computer or CI won't update the old one.
- Use a release keystore for anything public. Never commit it or its password: keep the file outside the repo, or gitignore it, and the password in a password manager.

### Uploading
- By hand is fine for occasional releases.
- To automate it, use itch.io's `butler` CLI from a GitHub Action, e.g. `butler push build/web lanthanum89/<game>:html5` and `butler push build/<game>.apk lanthanum89/<game>:android`. Keep the API key in a repository secret named `BUTLER_API_KEY`. Never put it in the workflow file.

### Credits
- Distributing a build is distributing the code, so third-party licence notices go with it. They are in the game (**Keys**, **Credits**), read from Godot at run time. Copy the notice in `CREDITS.md` on to the itch.io page too.

### Cozy Diorama specifics
- The project uses the Compatibility renderer everywhere, so the web, desktop and Android builds look the same. Tune the shaders, the palette and `TIMES` in it, never in Forward+. Things found out the hard way:
  - It adds shadowed lights on top in sRGB, so light energies that look right in Forward+ blow out.
  - Keep the camera's `near` and `far` close round the island. The default 4000 leaves the shadow map too coarse to show shadows.
  - Environment glow turns the island black, because the sky is a 2D canvas behind the 3D view.
  - 2D shaders can't read depth, so outlines are drawn by a 3D quad on the camera (`shaders/outline.gdshader`) before `shaders/pixelate.gdshader` runs.
- All the sound is generated in code. Test it in the browser build early, with Thread Support off.
- On the web, Photo (P) downloads the picture, because `user://` is hidden in the browser's storage. "My art" and the island still live there, so they go if the player clears their browser data.
- Right-drag, Q / E and the keyboard shortcuts don't exist on a phone. The touch controls work in Chromium emulating a tablet (tap, drag, pinch, two-finger slide, swipe, drawing, naming). On a phone they work too, but the layout is built for 1280 x 800, so the buttons shrink to about 17 px high on a phone held sideways. Treat phones as unsupported until there is a layout for them.
