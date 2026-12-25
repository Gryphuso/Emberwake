# Libraries

Shared WoW addon libraries, unchanged, as their authors ship them. Emberwake carries them itself so that its markers
don't depend on another addon having them. When another addon brings the same library, LibStub keeps the newest one.

| Library | Version | Author | Licence | Used for |
|---|---|---|---|---|
| HereBeDragons-2.0, HereBeDragons-Pins-2.0 | 2.18 (r35, r17) | Nevcairiel (Hendrik Leppkes), https://github.com/Nevcairiel/HereBeDragons | BSD (its .toc) | placing the markers on the world map and the minimap |
| CallbackHandler-1.0 | r8 | the Ace3 team | BSD (Ace3) | needed by HereBeDragons |
| LibStub | 2 | Kaelten, Cladhaire, ckknight, Mikk, Ammo, Nevcairiel, joshborke | public domain | needed by both |

Update: replace the files with a newer release, change nothing in them, run `python3 -I tools/test_all.py`.
