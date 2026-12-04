using System.Text.Json;
using Microsoft.Maui.Devices;
using Microsoft.Maui.Platform;
using Microsoft.Win32;
using Windows.System.Profile;

namespace IdiomRepro;

public sealed record ProbeResult(string Leg, string ProductName, string DeviceFamily, string Idiom, string OnIdiomValue, bool IsObfuscationDelayed, string Error);

public class ProbePage : ContentPage
{
	static readonly string leg = Environment.GetEnvironmentVariable("REPRO_LEG") ?? "";
	static readonly string outputDirectory = Environment.GetEnvironmentVariable("REPRO_OUT_DIR") ?? Path.Combine(AppContext.BaseDirectory, "results");

	readonly Entry passwordEntry = new() { IsPassword = true };

	public ProbePage()
	{
		if (leg == "fix")
		{
			passwordEntry.HandlerChanged += OnPasswordEntryHandlerChanged;
		}

		Content = passwordEntry;
		Loaded += (_, _) =>
		{
			Directory.CreateDirectory(outputDirectory);
			File.WriteAllText(Path.Combine(outputDirectory, "started.txt"), DateTime.UtcNow.ToString("O"));
			Write(Probe());
			Environment.Exit(0);
		};
	}

	// Workaround for the symptom only: Idiom cannot be overridden from user code (DeviceInfo.SetCurrent is internal).
	void OnPasswordEntryHandlerChanged(object? sender, EventArgs e)
	{
		if (passwordEntry.Handler?.PlatformView is MauiPasswordTextBox textBox)
		{
			textBox.IsObfuscationDelayed = false;
		}
	}

	ProbeResult Probe()
	{
		try
		{
			var productName = Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "ProductName", "")?.ToString() ?? "";
			var onIdiom = new OnIdiom<string> { Desktop = "Desktop", Default = "Default" };
			var isObfuscationDelayed = passwordEntry.Handler?.PlatformView is MauiPasswordTextBox textBox
				? textBox.IsObfuscationDelayed
				: throw new InvalidOperationException("The password Entry has no MauiPasswordTextBox.");
			return new ProbeResult(leg, productName, AnalyticsInfo.VersionInfo.DeviceFamily, DeviceInfo.Idiom.ToString(), onIdiom, isObfuscationDelayed, "");
		}
		catch (Exception exception)
		{
			return new ProbeResult(leg, "", "", "", "", false, exception.ToString());
		}
	}

	static void Write(ProbeResult result)
	{
		File.WriteAllText(Path.Combine(outputDirectory, "results.json"), JsonSerializer.Serialize(result, new JsonSerializerOptions { WriteIndented = true }));
		Console.WriteLine($"REPRO-RESULT leg={leg} family={result.DeviceFamily} idiom={result.Idiom} error={(result.Error.Length > 0 ? "yes" : "no")}");
		Console.Out.Flush();
	}
}
