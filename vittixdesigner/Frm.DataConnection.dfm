object frmDataConnection: TfrmDataConnection
  Left = 0
  Top = 0
  BorderIcons = [biSystemMenu, biMaximize]
  Caption = 'Data Connection'
  ClientHeight = 470
  ClientWidth = 540
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  DesignSize = (
    540
    470)
  TextHeight = 15
  object lblType: TLabel
    Left = 16
    Top = 20
    Width = 100
    Height = 15
    Caption = 'Database type:'
  end
  object cboType: TComboBox
    Left = 130
    Top = 16
    Width = 160
    Height = 23
    Style = csDropDownList
    ItemIndex = 0
    Text = 'SQLite'
    OnChange = cboTypeChange
    Items.Strings = (
      'SQLite'
      'Firebird')
    TabOrder = 0
  end
  object lblDatabase: TLabel
    Left = 16
    Top = 52
    Width = 100
    Height = 15
    Caption = 'Database file:'
  end
  object edtDatabase: TEdit
    Left = 130
    Top = 48
    Width = 310
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    TabOrder = 1
  end
  object btnBrowse: TButton
    Left = 448
    Top = 47
    Width = 76
    Height = 25
    Anchors = [akTop, akRight]
    Caption = 'Browse...'
    OnClick = btnBrowseClick
    TabOrder = 2
  end
  object lblServer: TLabel
    Left = 16
    Top = 84
    Width = 100
    Height = 15
    Caption = 'Server:'
  end
  object edtServer: TEdit
    Left = 130
    Top = 80
    Width = 310
    Height = 23
    TextHint = 'empty = this computer'
    Anchors = [akLeft, akTop, akRight]
    TabOrder = 3
  end
  object lblUser: TLabel
    Left = 16
    Top = 116
    Width = 100
    Height = 15
    Caption = 'User name:'
  end
  object edtUser: TEdit
    Left = 130
    Top = 112
    Width = 160
    Height = 23
    TabOrder = 4
  end
  object lblPassword: TLabel
    Left = 16
    Top = 148
    Width = 100
    Height = 15
    Caption = 'Pass&word:'
    FocusControl = edtPassword
  end
  object edtPassword: TEdit
    Left = 130
    Top = 144
    Width = 160
    Height = 23
    PasswordChar = '*'
    TextHint = 'not saved'
    TabOrder = 5
  end
  object lblClient: TLabel
    Left = 16
    Top = 180
    Width = 100
    Height = 15
    Caption = 'Client library:'
  end
  object edtClient: TEdit
    Left = 130
    Top = 176
    Width = 310
    Height = 23
    TextHint = 'fbclient.dll (default)'
    Anchors = [akLeft, akTop, akRight]
    TabOrder = 6
  end
  object btnClient: TButton
    Left = 448
    Top = 175
    Width = 76
    Height = 25
    Anchors = [akTop, akRight]
    Caption = 'Browse...'
    OnClick = btnClientClick
    TabOrder = 7
  end
  object lblSQL: TLabel
    Left = 16
    Top = 212
    Width = 200
    Height = 15
    Caption = 'Query (SELECT only):'
  end
  object mmoSQL: TMemo
    Left = 16
    Top = 232
    Width = 508
    Height = 184
    Anchors = [akLeft, akTop, akRight, akBottom]
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -13
    Font.Name = 'Consolas'
    Font.Style = []
    ParentFont = False
    ScrollBars = ssVertical
    TabOrder = 8
  end
  object btnTest: TButton
    Left = 16
    Top = 430
    Width = 120
    Height = 25
    Anchors = [akLeft, akBottom]
    Caption = 'Test Connection'
    OnClick = btnTestClick
    TabOrder = 9
  end
  object btnOK: TButton
    Left = 368
    Top = 430
    Width = 75
    Height = 25
    Anchors = [akRight, akBottom]
    Caption = 'OK'
    OnClick = btnOKClick
    TabOrder = 10
  end
  object btnCancel: TButton
    Left = 449
    Top = 430
    Width = 75
    Height = 25
    Anchors = [akRight, akBottom]
    Cancel = True
    Caption = 'Cancel'
    ModalResult = 2
    TabOrder = 11
  end
  object dlgOpen: TOpenDialog
    Options = [ofHideReadOnly, ofFileMustExist, ofEnableSizing]
    Left = 360
    Top = 120
  end
end
