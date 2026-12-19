# Addon simulations

The addons run in Lua 5.1 with the WoW API stubbed, no game needed.

    pip install --target ./pylua lupa
    PYTHONPATH=./pylua python3 tools/sim/epgp_sim.py Interface/AddOns/SoT_EPGP
    PYTHONPATH=./pylua python3 tools/sim/sot_sim.py Interface/AddOns/SoT

- `epgp_sim.py`: two or three officer clients exchanging SoT_EPGP sync
  messages: digests, missed months, alts, broken rows refused, one decay a
  week, one officer answering a query. Prints `all ok`.
- `sot_sim.py`: SoT loading (old data adopted), raid recording (SoT_EPGP\Raid) through
  events, options, slash commands, the tracker's error guard, character
  save timing (combat, noisy events, JSON at logout). Prints `saves ok`.

They don't prove the in-game API answers as stubbed; they catch logic
regressions before a release.

## web_data_sim.py

`SoT_WebData` (WebData.lua, written by SoT Companion): `/sotraid invite` (who is invited, skipped, offline; spacing; leader check) and SoT_EPGP's Wants (wishlist + the WoW Forever BiS addon's real `WFBIS_DATA`, voting-frame lines, item tooltip line). Needs WoWForeverBiS in Interface/AddOns.

    PYTHONPATH=<lupa> python3 tools/sim/web_data_sim.py
