program sipre_server;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Horse,
  Horse.Jhonson,
  Horse.CORS,
  uDatabase in 'uDatabase.pas',
  uRoutes in 'uRoutes.pas';

begin
  // Middlewares globales: JSON automático y CORS para peticiones desde Flutter Web/Mobile
  THorse
    .Use(Jhonson)
    .Use(CORS);

  RegisterRoutes;

  THorse.Listen(9000,
    procedure(Horse: THorse)
    begin
      Writeln('==================================================');
      Writeln('  SIPRE - Sistema Insurtech de Proteccion por Remesas');
      Writeln(Format('  Servidor REST activo en http://localhost:%d', [Horse.Port]));
      Writeln('==================================================');
    end);
end.
