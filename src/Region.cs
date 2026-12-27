// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Text.Json.Serialization;
using EmeraldExpansion.Sdk;

namespace PapermonField;

/// <summary>
/// A part of the world with its own switch: the maps on FireRed's tilesets, on Emerald's, or on Heart and Soul's. <paramref name="Frlg"/>
/// says whether a primary tileset has 640 blocks, as FireRed's do, or 512.
/// </summary>
internal sealed record Region(string Id, bool Frlg, string Prefix, string Root)
{
    public static readonly Region Kanto = new("kanto", true, "FR_", "FR_PALLET_TOWN"), Hoenn = new("hoenn", false, "EM_", "EM_LITTLEROOT_TOWN"),
        Johto = new("johto", true, "JO_", "JO_NEW_BARK_TOWN");

    public static readonly Region[] All = [Kanto, Hoenn, Johto];

    /// <summary>Blocks and tiles in a primary tileset.</summary>
    public int PrimaryCount => Frlg ? 640 : 512;

    /// <summary>The setting that turns it on and off, whose first choice is on.</summary>
    public string Setting => Id + "-3d";
}

/// <summary>A built map: its file, the maps a step or a door leads to, and the pieces for when the game changes its blocks.</summary>
internal sealed record FieldEntry(string File, string[] Beside, MapPieces Pieces)
{
    /// <summary>The map's name for the builders. The file of one that a mod changed has more to its name (<see cref="ChangedMaps"/>).</summary>
    [JsonIgnore]
    public string Map => ChangedMaps.MapOf(File);
}
