unit AccessibilityAnnotations;

// Dynamic annotations through the Windows accessibility property service (IAccPropServices). They change what
// screen readers read from a window without firing accessibility events or calling speech.

interface

uses
  System.Classes,

  Winapi.Messages, Winapi.Windows,

  Vcl.Controls;

type
  // The oleacc.h layout up to ClearHwndProps; Winapi.OleAcc declares a marshalling stand-in instead of HWND.
  IAccPropServicesHwnd = interface(IUnknown)
    ['{6E26E776-04F0-495D-80E4-3330352E3169}']
    function SetPropValue(aIdString: PByte; aIdStringLength: DWORD; aProp: TGUID; aValue: TVarData): HResult;
      stdcall;
    function SetPropServer(aIdString: PByte; aIdStringLength: DWORD; aProps: PGUID; aCount: Integer;
      const aServer: IUnknown; aScope: Integer): HResult; stdcall;
    function ClearProps(aIdString: PByte; aIdStringLength: DWORD; aProps: PGUID; aCount: Integer): HResult; stdcall;
    function SetHwndProp(aWindow: HWND; aObject, aChild: DWORD; aProp: TGUID; aValue: TVarData): HResult; stdcall;
    function SetHwndPropStr(aWindow: HWND; aObject, aChild: DWORD; aProp: TGUID; aValue: PWideChar): HResult;
      stdcall;
    function SetHwndPropServer(aWindow: HWND; aObject, aChild: DWORD; aProps: PGUID; aCount: Integer;
      const aServer: IUnknown; aScope: Integer): HResult; stdcall;
    function ClearHwndProps(aWindow: HWND; aObject, aChild: DWORD; aProps: PGUID; aCount: Integer): HResult; stdcall;
  end;

  // Gives a control a fixed accessible name while its caption stays as it is. The name is set again whenever the
  // control's window handle is created anew, and removed when the handle is destroyed. The control owns it.
  TAccessibleNameAnnotation = class(TComponent)
  private
    fControl: TWinControl;
    fAccessibleName: string;
    fControlWindowProc: TWndMethod;
    procedure ControlWindowProc(var aMessage: TMessage);
    procedure Apply;
  public
    constructor Create(aControl: TWinControl; const aAccessibleName: string); reintroduce;
    destructor Destroy; override;
  end;

// Overrides the state Windows reports for a window's client object. A state of 0 removes the correction again.
procedure AnnotateState(aWindow: HWND; aState: Integer);
// Overrides the name Windows reports for a window's client object. An empty name removes the correction again.
procedure AnnotateName(aWindow: HWND; const aName: string);

implementation

uses
  System.SysUtils,
  System.Win.ComObj, // initialises COM for the annotations

  Winapi.ActiveX, Winapi.OleAcc;

function TryGetServices(out aServices: IAccPropServicesHwnd): Boolean;
begin
  Result := Succeeded(CoCreateInstance(CLSID_AccPropServices, nil, CLSCTX_INPROC_SERVER, IAccPropServicesHwnd,
    aServices));
end;

procedure ClearProperty(const aServices: IAccPropServicesHwnd; aWindow: HWND; aProperty: TGUID);
begin
  // Clearing a window that has no annotation is harmless, and nothing else can be done if clearing fails.
  aServices.ClearHwndProps(aWindow, DWORD(OBJID_CLIENT), CHILDID_SELF, @aProperty, 1);
end;

procedure AnnotateState(aWindow: HWND; aState: Integer);
var
  lServices: IAccPropServicesHwnd;
  lState: TVarData;
begin
  // Without the annotation the control keeps the state Windows gives it; it stays usable, so no error.
  if not TryGetServices(lServices) then
    Exit;
  if aState <> 0 then
  begin
    lState := Default(TVarData);
    lState.VType := varInteger;
    lState.VInteger := aState;
    if Succeeded(lServices.SetHwndProp(aWindow, DWORD(OBJID_CLIENT), CHILDID_SELF, PROPID_ACC_STATE, lState)) then
      Exit;
  end;
  // A failed update could leave an earlier, now wrong state behind; what Windows reports is better than that.
  ClearProperty(lServices, aWindow, PROPID_ACC_STATE);
end;

procedure AnnotateName(aWindow: HWND; const aName: string);
var
  lServices: IAccPropServicesHwnd;
begin
  // Without the annotation the control keeps its caption as its name; it stays usable, so no error.
  if not TryGetServices(lServices) then
    Exit;
  if (aName <> '') and
    Succeeded(lServices.SetHwndPropStr(aWindow, DWORD(OBJID_CLIENT), CHILDID_SELF, PROPID_ACC_NAME, PChar(aName))) then
    Exit;
  ClearProperty(lServices, aWindow, PROPID_ACC_NAME);
end;

constructor TAccessibleNameAnnotation.Create(aControl: TWinControl; const aAccessibleName: string);
begin
  inherited Create(aControl);
  fControl := aControl;
  fAccessibleName := aAccessibleName;
  fControlWindowProc := fControl.WindowProc;
  fControl.WindowProc := ControlWindowProc;
  Apply;
end;

destructor TAccessibleNameAnnotation.Destroy;
var
  lCurrent, lHook: TWndMethod;
begin
  // Another hook installed later would be cut off by a restore, so only an unchanged chain is restored.
  lCurrent := fControl.WindowProc;
  lHook := ControlWindowProc;
  if (TMethod(lCurrent).Code = TMethod(lHook).Code) and (TMethod(lCurrent).Data = TMethod(lHook).Data) then
    fControl.WindowProc := fControlWindowProc;
  inherited;
end;

procedure TAccessibleNameAnnotation.ControlWindowProc(var aMessage: TMessage);
begin
  fControlWindowProc(aMessage);
  case aMessage.Msg of
    WM_CREATE: Apply;
    WM_DESTROY:
      if fControl.HandleAllocated then
        AnnotateName(fControl.Handle, '');
  end;
end;

procedure TAccessibleNameAnnotation.Apply;
begin
  if fControl.HandleAllocated then
    AnnotateName(fControl.Handle, fAccessibleName);
end;

end.
