object frmCommitDialog: TfrmCommitDialog
  Left = 0
  Top = 0
  ActiveControl = lstFiles
  BorderIcons = [biSystemMenu]
  Caption = 'Commit selected files'
  ClientHeight = 492
  ClientWidth = 680
  Color = clBtnFace
  Constraints.MinHeight = 424
  Constraints.MinWidth = 520
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -13
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  Padding.Left = 16
  Padding.Top = 16
  Padding.Right = 16
  Padding.Bottom = 16
  Position = poOwnerFormCenter
  Scaled = True
  OnCloseQuery = FormCloseQuery
  OnKeyDown = FormKeyDown
  TextHeight = 17
  object pnlRepository: TPanel
    Left = 16
    Top = 16
    Width = 648
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    Padding.Bottom = 10
    TabOrder = 0
    object edtRepository: TEdit
      AlignWithMargins = True
      Left = 0
      Top = 21
      Width = 648
      Height = 25
      Margins.Left = 0
      Margins.Top = 4
      Margins.Right = 0
      Margins.Bottom = 0
      Align = alClient
      TabOrder = 0
      ReadOnly = True
    end
    object lblRepository: TStaticText
      Left = 0
      Top = 0
      Width = 648
      Height = 17
      Align = alTop
      Caption = '&Repository'
      FocusControl = edtRepository
      TabOrder = 1
    end
  end
  object pnlFiles: TPanel
    Left = 16
    Top = 72
    Width = 648
    Height = 220
    Align = alClient
    BevelOuter = bvNone
    Padding.Bottom = 10
    TabOrder = 1
    object lstFiles: TListView
      AlignWithMargins = True
      Left = 0
      Top = 21
      Width = 648
      Height = 189
      Margins.Left = 0
      Margins.Top = 4
      Margins.Right = 0
      Margins.Bottom = 0
      Align = alClient
      TabOrder = 0
      Checkboxes = True
      Columns = <
        item
          AutoSize = True
          Caption = 'File and state'
        end>
      HideSelection = False
      ReadOnly = True
      RowSelect = True
      ShowColumnHeaders = False
      ViewStyle = vsReport
      OnItemChecked = lstFilesItemChecked
    end
    object lblFiles: TStaticText
      Left = 0
      Top = 0
      Width = 648
      Height = 17
      Align = alTop
      Caption = 'Changed &files'
      FocusControl = lstFiles
      TabOrder = 1
    end
  end
  object pnlMessage: TPanel
    Left = 16
    Top = 292
    Width = 648
    Height = 152
    Align = alBottom
    BevelOuter = bvNone
    Padding.Bottom = 10
    TabOrder = 2
    object memMessage: TMemo
      AlignWithMargins = True
      Left = 0
      Top = 21
      Width = 648
      Height = 100
      Margins.Left = 0
      Margins.Top = 4
      Margins.Right = 0
      Margins.Bottom = 0
      Align = alClient
      TabOrder = 0
      ScrollBars = ssVertical
      WantReturns = True
      OnChange = SelectionChanged
    end
    object lblMessage: TStaticText
      Left = 0
      Top = 0
      Width = 648
      Height = 17
      Align = alTop
      Caption = 'Commit &message'
      FocusControl = memMessage
      TabOrder = 1
    end
    object lblHint: TStaticText
      AlignWithMargins = True
      Left = 0
      Top = 125
      Width = 648
      Height = 17
      Margins.Left = 0
      Margins.Top = 4
      Margins.Right = 0
      Margins.Bottom = 0
      Align = alBottom
      AutoSize = False
      ShowAccelChar = False
      TabOrder = 2
    end
  end
  object pnlActions: TPanel
    Left = 16
    Top = 444
    Width = 648
    Height = 32
    Align = alBottom
    BevelOuter = bvNone
    TabOrder = 3
    object btnCommit: TButton
      AlignWithMargins = True
      Left = 440
      Top = 0
      Width = 100
      Height = 32
      Margins.Left = 0
      Margins.Top = 0
      Margins.Right = 8
      Margins.Bottom = 0
      Align = alRight
      Caption = 'C&ommit'
      Default = True
      Enabled = False
      TabOrder = 0
      OnClick = btnCommitClick
    end
    object btnCancel: TButton
      Left = 548
      Top = 0
      Width = 100
      Height = 32
      Align = alRight
      Cancel = True
      Caption = '&Cancel'
      ModalResult = 2
      TabOrder = 1
    end
  end
end
