#!/usr/bin/env bash
# Idempotently patch SDL2's UIKit backend so SDL windows attach to the active
# UIWindowScene. SDL 2.30.x creates its window with initWithFrame: and never
# assigns a scene; on modern iOS the window then never becomes visible.
# Usage: patch-sdl-uikit.sh <sdl2-source-dir>
set -euo pipefail

SRC="${1:?usage: patch-sdl-uikit.sh <sdl2-source-dir>}"
FILE="$SRC/src/video/uikit/SDL_uikitwindow.m"
MARKER="hypseus_windowscene_patch"

[ -f "$FILE" ] || { echo "patch-sdl-uikit: $FILE not found, skipping"; exit 0; }
if grep -q "$MARKER" "$FILE"; then
  echo "patch-sdl-uikit: already applied"
  exit 0
fi

python3 - "$FILE" <<'PY'
import sys
path = sys.argv[1]
src = open(path).read()
old = '''        /* ignore the size user requested, and make a fullscreen window */
        /* !!! FIXME: can we have a smaller view? */
        UIWindow *uiwindow = [[SDL_uikitwindow alloc] initWithFrame:data.uiscreen.bounds];'''
new = '''        /* ignore the size user requested, and make a fullscreen window */
        /* !!! FIXME: can we have a smaller view? */
        /* hypseus_windowscene_patch: on iOS 13+ a window without an explicit
         * scene may never become visible; attach the active window scene. */
        UIWindow *uiwindow = nil;
        if (@available(iOS 13.0, *)) {
            UIWindowScene *activeScene = nil;
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) {
                    continue;
                }
                if (scene.activationState == UISceneActivationStateForegroundActive) {
                    activeScene = (UIWindowScene *)scene;
                    break;
                }
                if (activeScene == nil) {
                    activeScene = (UIWindowScene *)scene;
                }
            }
            if (activeScene != nil) {
                uiwindow = [[SDL_uikitwindow alloc] initWithWindowScene:activeScene];
                uiwindow.frame = data.uiscreen.bounds;
            }
        }
        if (uiwindow == nil) {
            uiwindow = [[SDL_uikitwindow alloc] initWithFrame:data.uiscreen.bounds];
        }'''
if old not in src:
    print('patch-sdl-uikit: target snippet not found in %s' % path, file=sys.stderr)
    sys.exit(1)
src = src.replace(old, new, 1)
open(path, 'w').write(src)
print('patch-sdl-uikit: applied to %s' % path)
PY
