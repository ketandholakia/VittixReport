program VittixReportTests;

{$IFNDEF TESTINSIGHT}
{$APPTYPE CONSOLE}
{$ENDIF}{$STRONGLINKTYPES ON}
uses
  System.SysUtils,
  {$IFDEF TESTINSIGHT}
  TestInsight.DUnitX,
  {$ENDIF }
  DUnitX.Loggers.Console,
  DUnitX.Loggers.Xml.NUnit,
  DUnitX.TestFramework,
  Test.Vittix.Report.Engine in 'Test.Vittix.Report.Engine.pas',
  Test.Vittix.Report.Undo in 'Test.Vittix.Report.Undo.pas',
  Test.Vittix.Report.UndoCommands in 'Test.Vittix.Report.UndoCommands.pas',
  Test.Vittix.Report.PropertyBridge in 'Test.Vittix.Report.PropertyBridge.pas',
  Test.Vittix.Report.PdfHelpers in 'Test.Vittix.Report.PdfHelpers.pas',
  Test.Vittix.Report.PdfStreamCompression in 'Test.Vittix.Report.PdfStreamCompression.pas',
  Test.Vittix.Report.Objects.Chart in 'Test.Vittix.Report.Objects.Chart.pas',
  Test.Vittix.Report.Serializer in 'Test.Vittix.Report.Serializer.pas',
  Test.Vittix.Report.Expressions in 'Test.Vittix.Report.Expressions.pas',
  Test.Vittix.Report.Characterization in 'Test.Vittix.Report.Characterization.pas',
  Test.Vittix.Report.Phase1 in 'Test.Vittix.Report.Phase1.pas',
  Test.Vittix.Report.Phase2 in 'Test.Vittix.Report.Phase2.pas',
  Test.Vittix.Report.Phase3 in 'Test.Vittix.Report.Phase3.pas',
  Test.Vittix.Report.Phase4A in 'Test.Vittix.Report.Phase4A.pas',
  Test.Vittix.Report.ExpressionLegacyReference in 'Test.Vittix.Report.ExpressionLegacyReference.pas',
  Test.Vittix.Report.Phase4B in 'Test.Vittix.Report.Phase4B.pas',
  Test.Vittix.Report.Phase4B2B in 'Test.Vittix.Report.Phase4B2B.pas',
  Test.Vittix.Report.Phase5.Benchmark in 'Test.Vittix.Report.Phase5.Benchmark.pas',
  Test.Vittix.Report.Phase6.DetailTraversal in 'Test.Vittix.Report.Phase6.DetailTraversal.pas',
  Test.Vittix.Report.Phase6.OutputCoverage in 'Test.Vittix.Report.Phase6.OutputCoverage.pas',
  Test.Gap005.OutputGuard in 'Test.Gap005.OutputGuard.pas',
  Test.Gap005.LazyRaster in 'Test.Gap005.LazyRaster.pas',
  Test.Gap005.PrintPath in 'Test.Gap005.PrintPath.pas',
  Test.Vittix.Runner.Options in 'Test.Vittix.Runner.Options.pas',
  Vittix.Runner.Options in '..\tools\runner\Vittix.Runner.Options.pas',
  Vittix.Runner.Discovery in '..\tools\runner\Vittix.Runner.Discovery.pas',
  Test.Vittix.Runner.Discovery in 'Test.Vittix.Runner.Discovery.pas',
  Vittix.Runner.Baseline in '..\tools\runner\Vittix.Runner.Baseline.pas',
  Test.Vittix.Runner.Baseline in 'Test.Vittix.Runner.Baseline.pas',
  Vittix.Runner.Baseline.Legacy in '..\tools\runner\Vittix.Runner.Baseline.Legacy.pas',
  Test.Vittix.Runner.Baseline.Legacy in 'Test.Vittix.Runner.Baseline.Legacy.pas',
  Vittix.Runner.Baseline.Policy in '..\tools\runner\Vittix.Runner.Baseline.Policy.pas',
  Test.Vittix.Runner.Baseline.Policy in 'Test.Vittix.Runner.Baseline.Policy.pas',
  Vittix.Runner.Results in '..\tools\runner\Vittix.Runner.Results.pas',
  Test.Vittix.Runner.Results in 'Test.Vittix.Runner.Results.pas',
  Vittix.Runner.Formatting in '..\tools\runner\Vittix.Runner.Formatting.pas',
  Vittix.Runner.TextFormatter in '..\tools\runner\Vittix.Runner.TextFormatter.pas',
    Test.Vittix.Runner.Formatting in 'Test.Vittix.Runner.Formatting.pas',
  Vittix.Runner.JsonFormatter in '..\tools\runner\Vittix.Runner.JsonFormatter.pas',
  Test.Vittix.Runner.JsonFormatter in 'Test.Vittix.Runner.JsonFormatter.pas',
  Vittix.Runner.ScriptTrace in '..\tools\runner\Vittix.Runner.ScriptTrace.pas',
  Test.Vittix.Runner.ScriptTrace in 'Test.Vittix.Runner.ScriptTrace.pas',
  Vittix.Runner.ExportVerification in '..\tools\runner\Vittix.Runner.ExportVerification.pas',
  Test.Vittix.Runner.ExportVerification in 'Test.Vittix.Runner.ExportVerification.pas',
  Vittix.Runner.ResultCollector in '..\tools\runner\Vittix.Runner.ResultCollector.pas',
  Test.Vittix.Runner.ResultCollector in 'Test.Vittix.Runner.ResultCollector.pas',
  Vittix.Runner.Resources in '..\tools\runner\Vittix.Runner.Resources.pas',
  Test.Vittix.Runner.Resources in 'Test.Vittix.Runner.Resources.pas',
  Test.Vittix.Report.Objects in 'Test.Vittix.Report.Objects.pas',
  Test.Vittix.Report.AggregatesCurrency in 'Test.Vittix.Report.AggregatesCurrency.pas',
  Test.Vittix.Report.AggregatesMixedTypes in 'Test.Vittix.Report.AggregatesMixedTypes.pas',
  Test.Vittix.Report.CapabilityGuard in 'Test.Vittix.Report.CapabilityGuard.pas',
  Test.Vittix.Report.FileSave in 'Test.Vittix.Report.FileSave.pas',
  Test.Vittix.Report.Objects.Barcode in 'Test.Vittix.Report.Objects.Barcode.pas',
  Test.Vittix.Report.Objects.QR in 'Test.Vittix.Report.Objects.QR.pas',
  Test.Vittix.Report.Objects.Memo in 'Test.Vittix.Report.Objects.Memo.pas',
  Test.Vittix.Report.Objects.CrossTab in 'Test.Vittix.Report.Objects.CrossTab.pas',
  Test.Vittix.Report.Objects.Text in 'Test.Vittix.Report.Objects.Text.pas',
  Test.Vittix.Report.ExportCapture in 'Test.Vittix.Report.ExportCapture.pas',
  Test.Vittix.Report.BlobImages in 'Test.Vittix.Report.BlobImages.pas',
  Test.Vittix.Report.ImagePathPolicy in 'Test.Vittix.Report.ImagePathPolicy.pas',
  Test.Vittix.Report.Diagnostics in 'Test.Vittix.Report.Diagnostics.pas',
  Test.Vittix.Report.DataSources in 'Test.Vittix.Report.DataSources.pas',
  Test.Vittix.Report.UDSAggregates in 'Test.Vittix.Report.UDSAggregates.pas',
  Test.Vittix.Report.VectorPDF.JPEG in 'Test.Vittix.Report.VectorPDF.JPEG.pas',
  Test.Vittix.Report.FirebirdIntegration in 'Test.Vittix.Report.FirebirdIntegration.pas',
  Test.Vittix.Report.Export.HTML in 'Test.Vittix.Report.Export.HTML.pas',
  Test.Vittix.Report.Export.Email in 'Test.Vittix.Report.Export.Email.pas',
  Test.Vittix.Report.Export.PDFSave in 'Test.Vittix.Report.Export.PDFSave.pas',
  Test.Vittix.Report.Export.Commands in 'Test.Vittix.Report.Export.Commands.pas',
  Test.Vittix.Report.SilentFailures in 'Test.Vittix.Report.SilentFailures.pas',
  Test.Vittix.Report.Export.XLSX in 'Test.Vittix.Report.Export.XLSX.pas',
  Test.Vittix.Report.Export.CSV in 'Test.Vittix.Report.Export.CSV.pas',
  Test.Vittix.Designer.DataConnection in 'Test.Vittix.Designer.DataConnection.pas',
  Test.Vittix.Report.CanvasState in 'Test.Vittix.Report.CanvasState.pas',
  Test.Vittix.Report.FontDecorations in 'Test.Vittix.Report.FontDecorations.pas',
  Test.Vittix.Designer.PreviewEmail in 'Test.Vittix.Designer.PreviewEmail.pas',
  Test.Vittix.Designer.Columns in 'Test.Vittix.Designer.Columns.pas',
  Test.Vittix.Designer.Chrome in 'Test.Vittix.Designer.Chrome.pas',
  Test.Vittix.Report.Columns in 'Test.Vittix.Report.Columns.pas',
  Test.Vittix.Report.StyleFontOptions in 'Test.Vittix.Report.StyleFontOptions.pas',
  Test.Vittix.Report.DesignerLoad in 'Test.Vittix.Report.DesignerLoad.pas',
  Test.Vittix.Report.DesignerZoom in 'Test.Vittix.Report.DesignerZoom.pas',
  Test.Vittix.Report.Pagination.Planner in 'Test.Vittix.Report.Pagination.Planner.pas',
  Test.Vittix.Report.Pagination.Streaming in 'Test.Vittix.Report.Pagination.Streaming.pas',
  Test.Vittix.Report.Pagination.Nested in 'Test.Vittix.Report.Pagination.Nested.pas',
  Test.Vittix.Report.IndicVectorPDF in 'Test.Vittix.Report.IndicVectorPDF.pas',
  Test.Vittix.Report.ExpressionAudit in 'Test.Vittix.Report.ExpressionAudit.pas',
  Test.Vittix.Report.Serializer.Registry in 'Test.Vittix.Report.Serializer.Registry.pas',
  Test.Vittix.Report.Component in 'Test.Vittix.Report.Component.pas',
  Test.Vittix.Report.DrawSuppression in 'Test.Vittix.Report.DrawSuppression.pas',
  Test.Vittix.Report.DpiReference in 'Test.Vittix.Report.DpiReference.pas',
  Test.Vittix.Report.DesignerContentCache in 'Test.Vittix.Report.DesignerContentCache.pas',
  Test.Vittix.Report.PreviewRetention in 'Test.Vittix.Report.PreviewRetention.pas',
  Test.Vittix.Designer.Preferences in 'Test.Vittix.Designer.Preferences.pas',
  Test.Vittix.Designer.PreviewExport in 'Test.Vittix.Designer.PreviewExport.pas',
  Test.Vittix.PrintJobOptions in 'Test.Vittix.PrintJobOptions.pas',
  Test.Vittix.Report.ParameterDeclarations in 'Test.Vittix.Report.ParameterDeclarations.pas',
  Test.Vittix.Designer.ParameterDeclarations in 'Test.Vittix.Designer.ParameterDeclarations.pas',
  Test.Vittix.Report.PdfOutline in 'Test.Vittix.Report.PdfOutline.pas',
  Test.Vittix.Report.PdfXref in 'Test.Vittix.Report.PdfXref.pas',
  Test.Vittix.Report.PdfBookmarkProducer in 'Test.Vittix.Report.PdfBookmarkProducer.pas',
  Test.Vittix.Report.PdfHyperlinks in 'Test.Vittix.Report.PdfHyperlinks.pas',
  Test.Vittix.Designer.ParameterPrompt in 'Test.Vittix.Designer.ParameterPrompt.pas',
  Test.Vittix.Report.LoadFromFileDiagnostics in 'Test.Vittix.Report.LoadFromFileDiagnostics.pas',
  Test.Vittix.Report.ParameterChoices in 'Test.Vittix.Report.ParameterChoices.pas',
  Test.Vittix.Designer.PreviewFind in 'Test.Vittix.Designer.PreviewFind.pas',
  Test.Vittix.Designer.PreviewThumbnails in 'Test.Vittix.Designer.PreviewThumbnails.pas',
  Test.Vittix.PrintJobDuplexPrinter in 'Test.Vittix.PrintJobDuplexPrinter.pas',
  Test.Vittix.Designer.PreviewCopyText in 'Test.Vittix.Designer.PreviewCopyText.pas',
  Test.Vittix.Report.NoDataBand in 'Test.Vittix.Report.NoDataBand.pas',
  Test.Vittix.Report.PageVariants in 'Test.Vittix.Report.PageVariants.pas',
  Test.Vittix.Report.FileCompatibility in 'Test.Vittix.Report.FileCompatibility.pas',
  Test.Vittix.Report.PortableCore in 'Test.Vittix.Report.PortableCore.pas',
  Test.Vittix.Expression.StringNumberFunctions in 'Test.Vittix.Expression.StringNumberFunctions.pas',
  Test.Vittix.Expression.DateFunctions in 'Test.Vittix.Expression.DateFunctions.pas',
  Test.Vittix.Report.StyleRules in 'Test.Vittix.Report.StyleRules.pas',
  Test.Vittix.Report.NamedStyles in 'Test.Vittix.Report.NamedStyles.pas',
  Test.Vittix.Designer.StyleRows in 'Test.Vittix.Designer.StyleRows.pas',
  Test.Vittix.Designer.StyleRuleRows in 'Test.Vittix.Designer.StyleRuleRows.pas',
  Test.Vittix.Designer.StyleCosmetics in 'Test.Vittix.Designer.StyleCosmetics.pas',
  Test.Vittix.Designer.StyleRename in 'Test.Vittix.Designer.StyleRename.pas',
  Test.Vittix.Expression.StatAggregates in 'Test.Vittix.Expression.StatAggregates.pas',
  Test.Vittix.Expression.DistinctAggregates in 'Test.Vittix.Expression.DistinctAggregates.pas',
  Test.Vittix.Report.BarcodeAddOns in 'Test.Vittix.Report.BarcodeAddOns.pas',
  Test.Vittix.Expression.RunningTotals in 'Test.Vittix.Expression.RunningTotals.pas',
  Test.Vittix.Expression.PageTotals in 'Test.Vittix.Expression.PageTotals.pas',
  Test.Vittix.Report.GroupPageBreaks in 'Test.Vittix.Report.GroupPageBreaks.pas',
  Test.Vittix.Report.StyleFonts in 'Test.Vittix.Report.StyleFonts.pas';

var
  runner : ITestRunner;
  results : IRunResults;
  logger : ITestLogger;
  nunitLogger : ITestLogger;
begin
{$IFDEF TESTINSIGHT}
  TestInsight.DUnitX.RunRegisteredTests;
  exit;
{$ENDIF}
  try
    //Check command line options, will exit if invalid
    TDUnitX.CheckCommandLine;
    //Create the test runner
    runner := TDUnitX.CreateRunner;
    //Tell the runner to use RTTI to find Fixtures
    runner.UseRTTI := True;
    //tell the runner how we will log things
    //Log to the console window
    logger := TDUnitXConsoleLogger.Create(true);
    runner.AddLogger(logger);
    //Generate an NUnit compatible XML File
    try
      nunitLogger := TDUnitXXMLNUnitFileLogger.Create(TDUnitX.Options.XMLOutputFile);
      runner.AddLogger(nunitLogger);
    except
      // XML logger may fail if directory doesn't exist; ignore
    end;
    runner.FailsOnNoAsserts := False; //when true, Evaluates an empty test as a failure

    //Run tests
    results := runner.Execute;

    // Print summary to stdout so it can be captured
    Writeln;
    Writeln(Format('Tests Run: %d, Passed: %d, Failed: %d, Errors: %d, Skipped: %d',
      [results.TestCount,
       results.PassCount,
       results.FailureCount,
       results.ErrorCount,
       results.IgnoredCount]));

    if not results.AllPassed then
      System.ExitCode := EXIT_ERRORS;

    {$IFNDEF CI}
    //We don't want this happening when running under CI.
    if TDUnitX.Options.ExitBehavior = TDUnitXExitBehavior.Pause then
    begin
      System.Write('Done.. press <Enter> key to quit.');
      System.Readln;
    end;
    {$ENDIF}
  except
    on E: Exception do
      System.Writeln(E.ClassName, ': ', E.Message);
  end;
end.
