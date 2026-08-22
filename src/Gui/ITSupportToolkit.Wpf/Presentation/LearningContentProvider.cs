using System.Text.Json;
using System.IO;

namespace ITSupportToolkit.Wpf.Presentation;

public static class LearningContentProvider
{
    public static LearningContent Load(string? layerDisplayName)
    {
        if (string.IsNullOrWhiteSpace(layerDisplayName)) return new();
        var fileName = layerDisplayName.ToLowerInvariant().Replace(' ', '-') + ".json";
        var path = Path.Combine(AppContext.BaseDirectory, "Content", "Learning", fileName);
        if (!File.Exists(path)) return new() { Concept = "Learning content is unavailable for this layer." };
        return JsonSerializer.Deserialize<LearningContent>(File.ReadAllText(path), new JsonSerializerOptions { PropertyNameCaseInsensitive = true }) ?? new();
    }
}
