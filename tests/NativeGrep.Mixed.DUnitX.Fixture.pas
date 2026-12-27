unit NativeGrep.Mixed.DUnitX.Fixture;

interface

uses DUnitX.TestFramework;

type
  [TestFixture]
  TMixedTests = class
  public
    [Test]
    [Category('Oracle')]
    procedure ByteAndStreamOracle;
    [Test]
    [Category('Corpus')]
    procedure MixedFilesAndReplacementCopies;
  end;

implementation

uses System.SysUtils, NativeGrep.Mixed.Tests;

procedure TMixedTests.ByteAndStreamOracle;
begin
  RunMixedOracleTests;
end;

procedure TMixedTests.MixedFilesAndReplacementCopies;
begin
  RunMixedCorpusTests(GetEnvironmentVariable('NATIVEGREP_TEST_CORPUS'));
end;

initialization
  TDUnitX.RegisterTestFixture(TMixedTests);
end.
