// Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.

using System.Diagnostics;
using System.Text.Json;
using Godot;
using PapermonField;

/// <summary>viewer -- jobs.json: draws chosen views of built maps with the mod's renderer, and writes PNGs.</summary>
public partial class Viewer : Node
{
    private sealed record Job(string Map, int X, int Y, int Vw, int Vh, int Width, int Height, string Out, double Time, string? Facing, Thing[]? Things, float Hour = -1, int Mosaic = 0, int Level = 1, Joined[]? Pieces = null, bool Closed = false,
        float Zoom = LowView.StartZoom);

    // A piece cut out of another build: from which cells of it, and how far it moves
    private sealed record Joined(string From, int[] Cells, int X, int Z);

    private sealed record Thing(string File, int X, int Y);

    private sealed record Jobs(string Baked, string Atlas, string Shaders, string Player, int Frames, Job[] Views);

    public override void _Ready()
    {
        int code = 0;
        try
        {
            string[] args = OS.GetCmdlineUserArgs();
            if (args[0] == "check")
            {
                Check(args[1..]);
            }
            else
            {
                Run(args[0]);
            }
        }
        catch (Exception error)
        {
            GD.PrintErr("FAILED ", error);
            code = 1;
        }

        GetTree().Quit(code);
    }

    // check <region folder>...: loads every map a setup built, as the game window would
    private static void Check(string[] folders)
    {
        foreach (string folder in folders)
        {
            var atlases = new Dictionary<string, TileAtlas>();
            var models = new System.Collections.Concurrent.ConcurrentDictionary<string, Lazy<BlockFile>>();
            int good = 0;
            foreach (string file in Directory.EnumerateFiles(folder, "*.field"))
            {
                try
                {
                    _ = new FieldMap(folder, Path.GetFileNameWithoutExtension(file), Atlas, models);
                    good++;
                }
                catch (Exception error)
                {
                    GD.PrintErr($"BAD {Path.GetFileName(file)}: {error}");
                }
            }

            GD.Print($"{folder}: {good} maps load");

            TileAtlas Atlas(string pair)
            {
                if (!atlases.TryGetValue(pair, out var atlas))
                {
                    using var packed = new System.IO.Compression.ZLibStream(File.OpenRead(Path.Combine(folder, pair + ".tiles")), System.IO.Compression.CompressionMode.Decompress);
                    using var all = new MemoryStream();
                    packed.CopyTo(all);
                    byte[] bytes = all.ToArray();
                    int half = (bytes.Length - LiveArt.Size) / 2;
                    atlases[pair] = atlas = new TileAtlas(32, half / (32 * 1024), bytes[..half], bytes[half..(half * 2)]) { Live = new LiveArt(bytes[(half * 2)..]) };
                }

                return atlas;
            }
        }
    }

    private static byte[] PlayerPicture(byte[] sheet, int frames, string? facing)
    {
        int frame = facing switch { "up" => 1, "left" or "right" => 2, _ => 0 };
        var pixels = new byte[16 * 32 * 4];
        for (int y = 0; y < 32; y++)
        {
            for (int x = 0; x < 16; x++)
            {
                int from = facing == "right" ? 15 - x : x;
                sheet.AsSpan((y * 16 * frames + frame * 16 + from) * 4, 4).CopyTo(pixels.AsSpan((y * 16 + x) * 4));
            }
        }

        return pixels;
    }

    private static Pose Solid(Thing thing)
    {
        var shape = new FieldObject(thing.File);
        return new Pose(shape.Width, shape.Height, shape.Picture, thing.X * 16, thing.Y * 16) { Solid = shape };
    }

    private static Field Join(string folder, Job job, Joined[] pieces)
    {
        BlockFile Open(string name) => new(Path.Combine(folder, name + ".field"));
        var files = pieces.Select(p => p.From).Distinct().ToDictionary(n => n, Open);
        var placed = pieces.Select(p =>
        {
            var cells = new CellRect(p.Cells[0], p.Cells[1], p.Cells[2], p.Cells[3]);
            // Written and read again, as the setup and the game do
            string file = Path.Combine(folder, "piece.tmp");
            FieldPieces.Cut(files[p.From], [cells], job.Closed).Write(file);
            GD.Print($"piece of {p.From}: {new FileInfo(file).Length / 1024} KB");
            return new PlacedPiece(new BlockFile(file), [cells.Moved(p.X, p.Z)], p.X, p.Z);
        }).ToArray();
        var own = Open(job.Map);
        var clock = Stopwatch.StartNew();
        var joined = FieldPieces.Join(own, placed, job.Closed);
        GD.Print($"{job.Map} joined in {clock.ElapsedMilliseconds} ms");
        return joined;
    }

    private static void Run(string path)
    {
        var jobs = JsonSerializer.Deserialize<Jobs>(File.ReadAllText(path), new JsonSerializerOptions(JsonSerializerDefaults.Web)) ?? throw new InvalidDataException($"{path} has no jobs");
        var device = RenderingServer.CreateLocalRenderingDevice();
        var renderer = new FieldRenderer(device, name => File.ReadAllText(Path.Combine(jobs.Shaders, name)));
        var atlases = new Dictionary<string, TileAtlas>();
        TileAtlas Atlas(string pair)
        {
            if (!atlases.TryGetValue(pair, out var atlas))
            {
                byte[] under = File.ReadAllBytes(Path.Combine(jobs.Atlas, pair + ".under"));
                atlases[pair] = atlas = new TileAtlas(32, under.Length / (32 * 1024), under, File.ReadAllBytes(Path.Combine(jobs.Atlas, pair + ".over")));
            }

            return atlas;
        }

        var sheet = File.ReadAllBytes(jobs.Player);
        var models = new System.Collections.Concurrent.ConcurrentDictionary<string, Lazy<BlockFile>>();
        foreach (var job in jobs.Views)
        {
            var clock = Stopwatch.StartNew();
            using var map = job.Pieces is not { } pieces ? new FieldMap(jobs.Baked, job.Map, Atlas, models) : new FieldMap(jobs.Baked, Join(jobs.Baked, job, pieces), Atlas, models);
            long read = clock.ElapsedMilliseconds;
            map.Upload(renderer.Gpu);
            var pose = new Pose(16, 32, PlayerPicture(sheet, jobs.Frames, job.Facing), job.X * 16, job.Y * 16) { Player = true };
            var light = new DayLight().At(job.Hour, 0);
            float cameraX = job.X * 16 + 8 - job.Vw / 2f, cameraY = job.Y * 16 + 8 - job.Vh / 2f;
            var picture = renderer.Draw(map, new FieldFrame(cameraX, cameraY, job.Vw, job.Vh, job.Width, job.Height, job.Time, [.. (job.Things ?? []).Select(Solid), pose])
            {
                Mosaic = job.Mosaic,
                View = (FieldView)job.Level,
                Zoom = job.Zoom,
                Dusk = light.Dusk,
                Shade = light.Shade,
                Player = (job.X * 16, job.Y * 16),
            });
            device.Submit();
            device.Sync();
            long drawn = clock.ElapsedMilliseconds;
            byte[] pixels = device.TextureGetData(picture.Texture, 0);
            Image.CreateFromData(job.Width, job.Height, false, Image.Format.Rgba8, pixels).SavePng(job.Out);
            GD.Print($"{job.Map} read {read} ms, drawn {drawn - read} ms -> {job.Out}");
        }

        renderer.Dispose();
        device.Free();
    }
}
