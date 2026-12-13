using System;
using System.IO;
using System.Text;
using Microsoft.Build.Framework;
using Microsoft.Build.Logging;

public sealed class WindowsBuildLogger : ILogger
{
    private readonly StreamWriter output = new StreamWriter(
        Console.OpenStandardOutput(), new UTF8Encoding(false)) { AutoFlush = true };
    private ConsoleLogger logger;

    public LoggerVerbosity Verbosity { get; set; }
    public string Parameters { get; set; }

    public void Initialize(IEventSource eventSource)
    {
        logger = new ConsoleLogger(Verbosity, output.Write, null, null);
        logger.Parameters = Parameters;
        logger.Initialize(eventSource);
    }

    public void Shutdown()
    {
        logger.Shutdown();
        output.Flush();
    }
}
