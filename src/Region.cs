// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Text.Json.Serialization;
using EmeraldExpansion.Sdk;

namespace PapermonField;

/// <summary>A part of the world with its own switch: the maps on FireRed's tilesets, or the ones on Emerald's.</summary>
internal sealed record Region(string Id, bool Frlg, string Prefix, string Root)
{
    public static readonly Region Kanto = new("kanto", true, "FR_", "FR_PALLET_TOWN"), Hoenn = new("hoenn", false, "EM_", "EM_LITTLEROOT_TOWN");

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
