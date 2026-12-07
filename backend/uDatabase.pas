unit uDatabase;

interface

uses
  System.SysUtils,
  System.Classes,
  System.JSON,
  FireDAC.Comp.Client,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.PG,
  FireDAC.Phys.PGDef;

type
  TSipreDatabase = class
  private
    class function CreateConnection: TFDConnection;
  public
    class function ProcessRemittance(const APayload: TJSONObject): TJSONObject;
    class function GetActivePoliciesByNationalId(const ANationalId: string): TJSONArray;
  end;

implementation

class function TSipreDatabase.CreateConnection: TFDConnection;
begin
  Result := TFDConnection.Create(nil);
  try
    Result.DriverName := 'PG';
    // En producción, leer estas variables desde el entorno (GetEnvironmentVariable)
    Result.Params.Values['Server'] := GetEnvironmentVariable('DB_HOST');
    if Result.Params.Values['Server'].IsEmpty then
      Result.Params.Values['Server'] := 'localhost';

    Result.Params.Values['Port'] := '5432';
    Result.Params.Values['Database'] := 'sipre_db';
    Result.Params.Values['User_Name'] := 'postgres';
    Result.Params.Values['Password'] := 'postgres';
    Result.LoginPrompt := False;
    Result.Connected := True;
  except
    Result.Free;
    raise;
  end;
end;

class function TSipreDatabase.ProcessRemittance(const APayload: TJSONObject): TJSONObject;
var
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LJsonResultStr: string;
begin
  LConn := CreateConnection;
  LQuery := TFDQuery.Create(nil);
  try
    LQuery.Connection := LConn;
    LQuery.SQL.Text :=
      'SELECT sp_process_remittance_and_emit_policy(' +
      '  :p_external_ref, :p_sender_country, :p_national_id, ' +
      '  :p_full_name, :p_phone_number, :p_amount_usd, :p_rail_provider' +
      ')::TEXT AS result_json';

    LQuery.ParamByName('p_external_ref').AsString := APayload.GetValue<string>('external_reference', '');
    LQuery.ParamByName('p_sender_country').AsString := APayload.GetValue<string>('sender_country', '');
    LQuery.ParamByName('p_national_id').AsString := APayload.GetValue<string>('national_id', '');
    LQuery.ParamByName('p_full_name').AsString := APayload.GetValue<string>('full_name', '');
    LQuery.ParamByName('p_phone_number').AsString := APayload.GetValue<string>('phone_number', '');
    LQuery.ParamByName('p_amount_usd').AsFloat := APayload.GetValue<Double>('amount_usd', 0.0);
    LQuery.ParamByName('p_rail_provider').AsString := APayload.GetValue<string>('rail_provider', '');

    LQuery.Open;
    LJsonResultStr := LQuery.FieldByName('result_json').AsString;
    Result := TJSONObject.ParseJSONValue(LJsonResultStr) as TJSONObject;
  finally
    LQuery.Free;
    LConn.Free;
  end;
end;

class function TSipreDatabase.GetActivePoliciesByNationalId(const ANationalId: string): TJSONArray;
var
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LItem: TJSONObject;
begin
  Result := TJSONArray.Create;
  LConn := CreateConnection;
  LQuery := TFDQuery.Create(nil);
  try
    LQuery.Connection := LConn;
    LQuery.SQL.Text :=
      'SELECT mp.policy_number, ip.name AS plan_name, mp.start_date, mp.end_date, ' +
      '       mp.status, ip.coverage_details::TEXT AS coverage ' +
      'FROM micro_policies mp ' +
      'JOIN beneficiaries b ON b.id = mp.beneficiary_id ' +
      'JOIN insurance_plans ip ON ip.id = mp.plan_id ' +
      'WHERE b.national_id = :national_id AND mp.status = ''ACTIVE'' ' +
      'ORDER BY mp.end_date DESC';

    LQuery.ParamByName('national_id').AsString := ANationalId;
    LQuery.Open;

    while not LQuery.Eof do
    begin
      LItem := TJSONObject.Create;
      LItem.AddPair('policy_number', LQuery.FieldByName('policy_number').AsString);
      LItem.AddPair('plan_name', LQuery.FieldByName('plan_name').AsString);
      LItem.AddPair('start_date', DateToISO8601(LQuery.FieldByName('start_date').AsDateTime));
      LItem.AddPair('end_date', DateToISO8601(LQuery.FieldByName('end_date').AsDateTime));
      LItem.AddPair('status', LQuery.FieldByName('status').AsString);
      LItem.AddPair('coverage', TJSONObject.ParseJSONValue(LQuery.FieldByName('coverage').AsString));
      Result.AddElement(LItem);
      LQuery.Next;
    end;
  finally
    LQuery.Free;
    LConn.Free;
  end;
end;

end.
