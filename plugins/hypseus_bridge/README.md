# hypseus_bridge

Flutter plugin that embeds the Retro-Bluth/Hypseus iOS core.

The iOS implementation loads `hypseus.framework`, calls `SDL_SetMainReady`,
starts `HypseusMain` on a worker pthread, forwards the virtual touch controls
as SDL events, and reports emulator exit back to Dart.
