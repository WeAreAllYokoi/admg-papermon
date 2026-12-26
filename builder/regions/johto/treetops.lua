-- Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
-- Where Pokemon sit or walk about on trees: {column, row} for one that stays there, {left, top, right, bottom} for the raised cells it
-- walks on, where several that share some share one place. These are the ones that the 2D game draws over their tree. It hides the others
-- behind the leaves, and they stay hidden. Left out are those that a scene moves from the trees to the ground (Celebi, and Route 39's shadow).
-- Four numbers work outdoors only.
return {
  JO_BELLCHIME_TRAIL = {{10, 29}, {11, 29}, {24, 45}, {25, 27}, {25, 45}, {26, 27}, {29, 54}, {37, 12}, {38, 12}, {38, 54}, {41, 23}, {42, 23}, {44, 36}, {45, 36}},
  JO_ECRUTEAK_CITY = {{3, 41, 9, 41}, {9, 25}, {11, 29}, {12, 55, 16, 55}, {18, 55, 20, 55}, {57, 31}},
  JO_ILEX_FOREST = {{39, 56}, {45, 33}, {48, 12}, {51, 14}, {60, 53}, {67, 4}, {68, 6}},
  JO_MAHOGANYTOWN = {{28, 16}},
  JO_NEW_BARK_TOWN = {{7, 2}, {10, 27}, {16, 4}, {27, 21}},
  JO_ROUTE29 = {{39, 10}, {58, 29}, {62, 5}},
  JO_ROUTE30 = {{4, 7, 13, 14}, {16, 30}, {21, 42}, {36, 34}},
  JO_ROUTE33 = {{5, 14}},
  JO_ROUTE35 = {{24, 11, 29, 14}},
  JO_ROUTE36 = {{24, 1, 31, 10}},
  JO_ROUTE37 = {{2, 17, 7, 19}},
  JO_ROUTE38 = {{6, 14}, {43, 19, 47, 24}},
  JO_ROUTE39 = {{8, 34, 11, 39}},
  JO_ROUTE43 = {{1, 17, 5, 20}},
  JO_SAFARI_ZONE_LOW_LEFT = {{34, 24}},
  JO_SAFARI_ZONE_LOW_MID = {{32, 2, 36, 7}, {32, 23, 37, 27}},
  JO_SAFARI_ZONE_TOP_LEFT = {{0, 13, 5, 16}, {1, 7}, {10, 3}, {22, 2}},
  JO_SAFARI_ZONE_TOP_MID = {{1, 4, 4, 7}, {13, 21}},
}
