# Changelog

## 0.7.1 (2027-01-02)

- Fixed: the ride window could say "You have arrived" and ask for payment before the summon had come, when the driver's addon said so too early. It now waits for the summon, unless you already stand at the place.
- Fixed: the list stopped being kept ready in the background when the game refused one of the hidden channels. The next one is tried instead, four at most.
- After a finished ride the button says "Leave group" or "Done" instead of "Back to the list", and the window closes by itself after a few seconds. Switch that off under Settings, "Close when the ride is finished".

## 0.7.0 (2027-01-01)

- The list is kept ready while the window is closed. The addon stays in its hidden channel and only listens, so nothing extra is sent. It takes a few minutes to fill after login. Switch it off under Settings, "Keep the list ready".
- A driver who has been silent for six minutes is no longer shown. One who has not answered yet when you open the list is dimmed, with how long ago they were heard.

## 0.6.2 (2026-12-31)

- Fixed the warning "Binding CLICK WuberDriveButton:LeftButton was attempted to be loaded more than once". The key bindings and the big button now have names of their own, so they don't clash with Wuber's.
- If you set a key for FairSummon 0.6.1 in the game's Key Bindings, please set it again.

## 0.6.1 (2026-12-31)

First public version, based on Wuber 4.2.0.

- The addon is called FairSummon. It was called Bylund Summons up to 0.5.0, and settings saved under that name are taken over.
- The list no longer puts anybody first for a mark or a name: your favourite places, then open drivers, then the lowest price.

Everything that differs from Wuber is listed in [CHANGES.txt](FairSummon/CHANGES.txt).
