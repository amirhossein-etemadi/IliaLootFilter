======================================================================
  PoE2 Economy Loot Filter Generator — Quick-Start Guide
======================================================================

HOW TO RUN
----------
Double-click RunFilter.bat.

That's it.  A black window will open, ask you three short questions,
then save a .filter file exactly where Path of Exile 2 expects it.


WHAT THE THREE QUESTIONS MEAN
------------------------------

1) FILTER CONTEXT
   This controls how aggressive the filter is at hiding common clutter.

   Early Game      — Shows almost everything.  Crafting orbs like
                     Transmute and Augment are always highlighted even
                     when they're worth almost nothing, because you need
                     them for progression.  Good for Acts 1-3.

   Early Endgame   — Hides very cheap currency and low-level gear.
                     Focuses on items worth at least 2% of a Divine.
                     Good once you're mapping at medium tiers.

   Uber Endgame    — Strict.  Only highlights items worth 10%+ of a
                     Divine and top-tier bases (ilvl 80+).  Good for
                     high-tier maps and endgame bosses.

   When in doubt, start with Early Game and move up as you accumulate
   wealth.

2) LEAGUE
   The generator shows the current league at the top of the list.
   Just press 1 (or whichever number the current league is) and hit
   Enter.  If you play in a different league (Hardcore, Standard, etc.)
   pick that one instead.

3) SAVE LOCATION
   Press 1 to save to the default folder:
     Documents\My Games\Path of Exile 2\

   That is exactly where Path of Exile 2 looks for filter files, so
   picking 1 means the filter appears in-game immediately — no copying
   or moving needed.


HOW TO ACTIVATE THE FILTER IN-GAME
------------------------------------
1. Log in to Path of Exile 2.
2. Press Escape.
3. Go to Options -> Game (scroll down a bit).
4. Find the "Filters" dropdown.
5. Select the filter named something like:
     PoE2Economy_Early_Game_runes
   (The exact name includes your context and league choice.)
6. Click Accept or close Options.

The filter is now active.  Items on the ground will be highlighted
according to current economy prices.


KEEPING PRICES FRESH
---------------------
Prices change throughout the league.  To get updated prices, just
double-click RunFilter.bat again.  The generator contacts poe2scout.com
and overwrites the old filter file with a fresh one.

The generator caches prices for 30 minutes so repeated runs are fast.
To force a fresh fetch, you can delete the poe2filter_cache folder
that lives next to RunFilter.bat.


FILES IN THIS FOLDER
---------------------
RunFilter.bat          Double-click this to run the generator.
poe2-filter-gen.ps1    The actual generator script (no need to open it).
poe2filter_cache\      Price cache — auto-created on first run.
                       Safe to delete; it will be re-created next run.
README.txt             This file.


TROUBLESHOOTING
---------------
"I see a red error about the API"
  poe2scout.com may be temporarily down.  Wait a few minutes and try
  again.  The generator will use the last cached prices as a fallback
  if a cache file exists.

"The filter doesn't appear in-game"
  Make sure the file saved to:
    Documents\My Games\Path of Exile 2\
  Open that folder and confirm you see a .filter file there.
  If the filter still doesn't appear in the dropdown, restart the game.

"I want to run the .ps1 directly instead of using the .bat"
  Right-click poe2-filter-gen.ps1 -> Run with PowerShell.
  If Windows blocks it, open PowerShell manually and run:
    powershell -ExecutionPolicy Bypass -File "path\to\poe2-filter-gen.ps1"

"Prices seem wrong / out of date"
  Delete the poe2filter_cache folder and run again to force a fresh
  fetch from poe2scout.com.

======================================================================
