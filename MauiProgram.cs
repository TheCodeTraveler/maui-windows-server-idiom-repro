namespace IdiomRepro;

public static class MauiProgram
{
	public static MauiApp CreateMauiApp() => MauiApp.CreateBuilder().UseMauiApp<ReproApp>().Build();
}

public class ReproApp : Microsoft.Maui.Controls.Application
{
	protected override Microsoft.Maui.Controls.Window CreateWindow(IActivationState? activationState) => new(new ProbePage());
}
