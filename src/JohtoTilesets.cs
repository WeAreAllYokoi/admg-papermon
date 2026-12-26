// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

namespace PapermonField;

/// <summary>The tilesets of Johto's maps, which are Pokémon Heart and Soul's. A map belongs to Johto when its primary tileset is one of them.</summary>
internal static class JohtoTilesets
{
    private static readonly string[] Symbols =
    [
        "AzaleaTown_Gym_Hns", "AzaleaTown_Hns", "Barn_Hns", "BellchimeTrail_Hns", "BikeShop_Hns", "BlackthornGym_Hns",
        "Blackthorn_Hns", "BurnedTower_Hns", "Cafe_Hns", "Cave_Default_Hns", "Cave_DragonsDen_Hns", "Cave_Gray_Hns",
        "Cave_Ice_Hns", "CherrygroveCity_Hns", "CianwoodCity_Gym_Hns", "CianwoodCity_Hns", "DepartmentStore_Hns",
        "DragonsDen_Shrine_Hns", "EcruteakCity_Gym_Hns", "EcruteakTheater_Hns", "Ecruteak_City_Hns", "GameCorner_Hns",
        "Gate_Standard_Hns", "GoldenrodCity_TrainStation_Hns", "GoldenrodUndergroundRocket_Hns", "GoldenrodUndergroundTunnel_Hns",
        "Goldenrod_Hns", "Goldenrod_Underground_Storage_Hns", "HallOfFame_Hns", "House_2_Hns", "House_Lab_Hns", "IlexForest_Hns",
        "IndigoPlateau_Hns", "JohtoBikeShop_Hns", "JohtoMart_Hns", "Johto_Building_Hns", "Johto_General_Hns",
        "Johto_NorthEast_Hns", "Johto_NorthWest_Hns", "Johto_South_Hns", "Kanto_General_Hns", "Kanto_PokemonCenter_Hns",
        "KurtsHouse_Hns", "Lighthouse_Hns", "MahoganyTown_Hns", "MtSilverSnow_Hns", "MtSilver_Ancient_Hns", "MtSilver_Exp_Hns",
        "NationalPark_Hns", "NewBarkTown_Hns", "OlivineCity_Hns", "PlayersHouse_Hns", "PokemonCenter_White_Hns",
        "PokemonDayCare_Hns", "PokemonLeague_Hns", "PortIndoor_Hns", "PowerPlant_GeneratorRoom_Hns", "Route32_Hns",
        "Route38_Farmland_Hns", "Route40_Hns", "RuinsOfAlphWriting_Hns", "RuinsOfAlph_B1F_Hns", "RuinsOfAlph_Outside_Hns",
        "SafariZoneJohto_Hns", "SafariZone_Entrance_Hns", "SaffronCity_Hns", "ShopRooftop_Hns", "SootopolisGym_Hns",
        "TrainerHill_Courtyard_Hns", "TrainerSchool_Hns", "VioletCity_Hns", "ViridianCity_Hns", "WhirlIslands_Hns", "ssaqua_Hns",
    ];

    /// <summary>What builder/regions/johto calls each tileset, by its symbol without "gTileset_".</summary>
    public static readonly Dictionary<string, string> Names = Symbols.ToDictionary(s => s, s => s[..^4].Replace("_", "", StringComparison.Ordinal).ToLowerInvariant());
}
