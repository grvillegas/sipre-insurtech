unit uRoutes;

interface

uses
  Horse,
  System.SysUtils,
  System.JSON,
  uDatabase;

procedure RegisterRoutes;

implementation

procedure RegisterRoutes;
begin
  // Healthcheck del servicio
  THorse.Get('/v1/health',
    procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
    begin
      Res.Send(TJSONObject.Create
        .AddPair('service', 'SIPRE API')
        .AddPair('status', 'online'));
    end);

  // Webhook para recepción de remesas y activación automática de microseguro
  THorse.Post('/v1/webhook/remittance',
    procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
    var
      LBody, LResult: TJSONObject;
      LStatus: string;
    begin
      LBody := Req.Body<TJSONObject>;

      if (LBody = nil) or
         LBody.GetValue<string>('external_reference', '').IsEmpty or
         LBody.GetValue<string>('national_id', '').IsEmpty or
         (LBody.GetValue<Double>('amount_usd', 0.0) <= 0) then
      begin
        Res.Status(400).Send(TJSONObject.Create.AddPair('error', 'Datos de remesa incompletos o inválidos'));
        Exit;
      end;

      try
        LResult := TSipreDatabase.ProcessRemittance(LBody);
        LStatus := LResult.GetValue<string>('status', '');

        if LStatus = 'duplicate' then
          Res.Status(409).Send(LResult)
        else
          Res.Status(201).Send(LResult);
      except
        on E: Exception do
          Res.Status(500).Send(TJSONObject.Create.AddPair('error', 'Error interno: ' + E.Message));
      end;
    end);

  // Endpoint para la App Flutter: Consultar pólizas activas por cédula del beneficiario
  THorse.Get('/v1/policies/:national_id',
    procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
    var
      LNationalId: string;
      LPolicies: TJSONArray;
    begin
      LNationalId := Req.Params['national_id'];
      try
        LPolicies := TSipreDatabase.GetActivePoliciesByNationalId(LNationalId);
        Res.Status(200).Send(TJSONObject.Create
          .AddPair('national_id', LNationalId)
          .AddPair('active_policies', LPolicies));
      except
        on E: Exception do
          Res.Status(500).Send(TJSONObject.Create.AddPair('error', 'Error consultando pólizas: ' + E.Message));
      end;
    end);
end;

end.
