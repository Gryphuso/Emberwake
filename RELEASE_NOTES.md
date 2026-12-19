# Emberwake 1.5.41

- Quest chains: every quest in Questie's Forever database was checked against the quest chains data.
  - 52 quests the data didn't have at all are added, in the zone or dungeon they belong to (among them 3 in Alcaz Prison, 1 in Blackmaw Hold, Darkspear Islands, Moonglade, Winterspring, Dire Maul and the "Saving the Best for Last" quests in Ironforge and Orgrimmar).
  - 13 quests that were only listed under another zone are now also listed in the zone they belong to (Riverglades, Moonglade, Mount Hyjal and more).
  - The two new raids no longer show "No quest data yet": Barrow Deeps lists "Secret of the Barrow Deeps", Hyjal Summit lists "The Gods of the Summit".
  - Left out: 9 quests Questie has no name or place for.
- A check (tools/chains/audit_questie.mjs) and a test now catch a dungeon or raid without quests, so this is found before it reaches the game.
