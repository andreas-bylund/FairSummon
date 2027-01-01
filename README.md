<img src="docs/logo.png" alt="" width="96">

# FairSummon

**Find a summon, or sell one. Nothing else.**

FairSummon shows which Warlocks are selling summons right now: where to, who, and for how much. Click one, press **Request summon**, and wait where you are. If you play a Warlock, the same addon gives you a queue and one button that takes you through each summon.

Commands: `/summons` or `/fsum`

<p>
  <img src="docs/list.png" alt="The list of drivers with place, status and price" width="380">
  <img src="docs/queue.png" alt="The Warlock's queue with one big button" width="246">
  <img src="docs/places.png" alt="The page Places with customers and estimated gold per hour" width="246">
</p>

*The pictures show example data. [One picture that explains it all](docs/infographic.png).*

## Install

1. Download this repository: **Code**, then **Download ZIP**.
2. Unzip it and copy the folder `FairSummon` to `World of Warcraft\_forever_\Interface\AddOns`. Copy only that folder.
3. Turn Wuber off in the AddOns list if you have it. Only one of them can run at a time.
4. Close the game completely, start it again and type `/summons`.

## Based on Wuber

FairSummon is a modified version of [Wuber](https://github.com/WuberAddon/wuber) 4.2.0 by Anita Lift and contributors. The network, the queue and the rides are Wuber's own code, so they work the same way. What is different is everything around them: the windows are plain, and a lot has been taken out.

**You do not need the same addon as the other player.** FairSummon and Wuber players see each other, ride with each other and sell to each other.

FairSummon is not made or supported by the author of Wuber. Please report problems in [this repository's issues](https://github.com/andreas-bylund/FairSummons/issues), not to them.

## What is different

| | Wuber 4.2.0 | FairSummon |
|---|---|---|
| Network, queue and rides | Yes | The same |
| Main window | Passenger window with themes and effects | One list: place, driver, status, price |
| Order of the list | Marked drivers can come first | Your own favourite places, then open drivers, then the lowest price. No name or mark goes first |
| Drivers under 1g | Hidden, except during Wuber Hour | Always shown |
| With the window closed | Leaves the channel after two minutes | Keeps listening, so the list is ready. Can be switched off |
| World map | Drivers shown from the start | Off until you switch it on |
| Food and water from Mages | Yes (Wuber Eats) | Removed |
| Adverts in public chat | Advertise button | Removed |
| Tips and news cards | Yes | Removed |
| Languages | Several | English only |
| Size on disk | About 100 MB | About 11 MB |

## For riders

- **One list.** Sort by place, driver, status or price, or search.
- **Favourites.** Put a star on the places you use and see them first.
- **Ready when you open it.** The addon listens quietly while the window is closed, so the list is usually filled already. It can be switched off.
- **Four clear steps.** Requested, in group, summon, pay.
- **Ask for a place** when nobody is selling it yet. Warlocks see what people ask for.
- **You pay by hand.** The addon never puts gold in a trade.

## For Warlocks

- **One button** that always says what the next click does: invite, summon, thank, remove.
- **Your queue, crew and shards** in one window, with a small panel for when you want the window closed.
- **Places.** See how many customers each place has by hour, how many others sell there, and an estimate of gold per hour. It counts only what your own game has heard, so it gets better the longer you play. The numbers stay on your computer.
- **Demand.** Be told when somebody asks for a place.

## Good to know

- **The list can be empty at first.** You see sellers who use FairSummon or Wuber and whom your game can hear. A new player may have to wait for the first one, and it can stay empty when nobody nearby on the network is selling.
- A summon still needs a Warlock and two more players at the portal, as always in the game.

## The code

| Folder | What it is |
|---|---|
| `FairSummon/Bylund` | FairSummon's own files: the list, the ride view, favourites, map marks, Places |
| `FairSummon/UI`, `Theme`, `FX` | The windows, based on Wuber 2.9.31 and changed here |
| `FairSummon/Core`, `Net`, `Drive` | The network, the rides and the queue, from Wuber 4.2.0 |

The messages sent between players are kept as Wuber sends them, so that both addons understand each other. Please keep it that way in a pull request. The code is Lua 5.1 and there is nothing to build.

## License

GPL-3.0-only, the same as Wuber. Copyright (c) 2026 Anita Lift and contributors. The original is at [github.com/WuberAddon/wuber](https://github.com/WuberAddon/wuber), and the changes are listed in [CHANGES.txt](FairSummon/CHANGES.txt). All pictures are drawn for this addon. Font: Inter, SIL Open Font License 1.1.
