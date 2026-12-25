unit Vittix.Compat.XML;

{
  Free Pascal only: the reading part of Delphi's XMLDoc and XMLIntf that the
  SVG exporter uses, over FPC's DOM unit.
}

interface

uses
  Classes, SysUtils, Variants;

type
  IXMLNodeList = interface;

  IXMLNode = interface
    function GetAttribute(const AName: string): Variant;
    function GetChildNodes: IXMLNodeList;
    function GetNodeName: string;
    function HasAttribute(const AName: string): Boolean;
    { Null when the attribute is missing. }
    property Attributes[const AName: string]: Variant read GetAttribute;
    property ChildNodes: IXMLNodeList read GetChildNodes;
    property NodeName: string read GetNodeName;
  end;

  IXMLNodeList = interface
    function GetCount: Integer;
    function GetNode(AIndex: Integer): IXMLNode;
    property Count: Integer read GetCount;
    property Nodes[AIndex: Integer]: IXMLNode read GetNode; default;
  end;

  { Nodes must not be used after the document is released. }
  IXMLDocument = interface
    function GetDocumentElement: IXMLNode;
    property DocumentElement: IXMLNode read GetDocumentElement;
  end;

function LoadXMLDocument(const AFileName: string): IXMLDocument;

implementation

uses
  DOM, XMLRead;

type
  TDomNode = DOM.TDOMNode;

  TXMLNode = class(TInterfacedObject, IXMLNode, IXMLNodeList)
  private
    FNode: TDomNode;
  public
    constructor Create(ANode: TDomNode);
    function GetAttribute(const AName: string): Variant;
    function GetChildNodes: IXMLNodeList;
    function GetNodeName: string;
    function HasAttribute(const AName: string): Boolean;
    function GetCount: Integer;
    function GetNode(AIndex: Integer): IXMLNode;
  end;

  TXMLFile = class(TInterfacedObject, IXMLDocument)
  private
    FDocument: TXMLDocument;
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    function GetDocumentElement: IXMLNode;
  end;

function LoadXMLDocument(const AFileName: string): IXMLDocument;
begin
  Result := TXMLFile.Create(AFileName);
end;

{ TXMLNode }

constructor TXMLNode.Create(ANode: TDomNode);
begin
  inherited Create;
  FNode := ANode;
end;

function TXMLNode.HasAttribute(const AName: string): Boolean;
begin
  Result := (FNode is TDOMElement) and TDOMElement(FNode).HasAttribute(AName);
end;

function TXMLNode.GetAttribute(const AName: string): Variant;
begin
  if HasAttribute(AName) then
    Result := TDOMElement(FNode).GetAttribute(AName)
  else
    Result := Null;
end;

function TXMLNode.GetChildNodes: IXMLNodeList;
begin
  Result := Self;
end;

function TXMLNode.GetNodeName: string;
begin
  Result := FNode.NodeName;
end;

function TXMLNode.GetCount: Integer;
begin
  Result := FNode.ChildNodes.Count;
end;

function TXMLNode.GetNode(AIndex: Integer): IXMLNode;
begin
  Result := TXMLNode.Create(FNode.ChildNodes[AIndex]);
end;

{ TXMLFile }

constructor TXMLFile.Create(const AFileName: string);
var
  Stream: TFileStream;
begin
  inherited Create;
  Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    ReadXMLFile(FDocument, Stream);
  finally
    Stream.Free;
  end;
end;

destructor TXMLFile.Destroy;
begin
  FDocument.Free;
  inherited;
end;

function TXMLFile.GetDocumentElement: IXMLNode;
begin
  Result := TXMLNode.Create(FDocument.DocumentElement);
end;

end.
