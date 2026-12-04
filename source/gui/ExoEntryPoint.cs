using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Text;

[assembly: AssemblyTitle("EXO bundled renderer entry")]
[assembly: AssemblyProduct("FuzeEXO")]
[assembly: AssemblyDescription("Compatibility entry for the renderer included with EXO Launcher")]
[assembly: AssemblyVersion("2026.12.4.4")]
[assembly: AssemblyFileVersion("2026.12.4.4")]
[assembly: AssemblyInformationalVersion("2026.12.04.4")]

internal static class ExoEntryPoint
{
    private static string Quote(string value)
    {
        var result = new StringBuilder("\"");
        int slashes = 0;
        foreach (char c in value)
        {
            if (c == '\\') { ++slashes; continue; }
            result.Append('\\', c == '"' ? slashes * 2 + 1 : slashes);
            result.Append(c); slashes = 0;
        }
        result.Append('\\', slashes * 2).Append('"');
        return result.ToString();
    }

    private static int Main(string[] args)
    {
        try
        {
            string root = AppDomain.CurrentDomain.BaseDirectory;
            string target = args.Length == 0 ? Path.Combine(root, "EXO Launcher.exe") :
                Path.Combine(root, "EXO-Runtime", "EXO-Renderer.exe");
            if (!File.Exists(target))
            {
                Console.Error.WriteLine("EXO is missing " + (args.Length == 0 ? "EXO Launcher.exe" : "EXO-Runtime/EXO-Renderer.exe") +
                    ". Extract the entire launcher ZIP into a new folder.");
                return 2;
            }
            var arguments = new StringBuilder();
            foreach (string value in args)
            {
                if (arguments.Length != 0) arguments.Append(' ');
                arguments.Append(Quote(value));
            }
            var info = new ProcessStartInfo(target, arguments.ToString());
            info.UseShellExecute = false;
            info.WorkingDirectory = Environment.CurrentDirectory;
            // These fixed paths always refer to this extracted package. Never
            // locate a renderer or its dependencies in another installation.
            info.EnvironmentVariables["EXO_BCPACK_TABLE"] = Path.Combine(root, "EXO-Runtime", "EXO-BCPack-v1.bin");
            info.EnvironmentVariables["VICTORY_STREAMLINE_DIR"] = Path.Combine(root, "Components", "Streamline");
            info.EnvironmentVariables["VICTORY_FIDELITYFX_DIR"] = Path.Combine(root, "Components", "FidelityFX");
            info.EnvironmentVariables["VICTORY_DXC"] = Path.Combine(root, "Components", "DXC");
            info.EnvironmentVariables["VICTORY_DXIL"] = Path.Combine(root, "Components", "DXC", "dxil.dll");
            using (var child = Process.Start(info))
            {
                if (args.Length == 0) return 0;
                child.WaitForExit();
                return child.ExitCode;
            }
        }
        catch (Exception e)
        {
            Console.Error.WriteLine("EXO could not start its bundled launcher or renderer: " + e.Message);
            return 2;
        }
    }
}
