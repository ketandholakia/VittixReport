unit Vittix.Compat.Messages;

{
  Free Pascal only: the window messages the preview handles, under their Delphi
  names. The LCL sends its own LM_ versions to controls.
}

interface

uses
  LMessages, LCLType;

const
  WM_HSCROLL = LM_HSCROLL;
  WM_VSCROLL = LM_VSCROLL;
  WM_SIZE = LM_SIZE;

type
  TWMHScroll = TLMHScroll;
  TWMVScroll = TLMVScroll;
  TWMSize = TLMSize;
  TCreateParams = LCLType.TCreateParams;

implementation

end.
