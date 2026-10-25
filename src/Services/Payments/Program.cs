using System.Data.SqlClient;

// -----------------------------------------------------------------------------
// payments-svc · Andes Market
// Recibe solicitudes de cobro de orders-svc, llama a la pasarela de pagos
// externa y recibe su webhook con el resultado final.
// Servicio interno: solo se llama desde dentro del clúster.
// -----------------------------------------------------------------------------
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

builder.Services.AddHttpClient("pasarela")
    .ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler
    {
        // El certificado de la pasarela en el ambiente de pruebas es autofirmado
        ServerCertificateCustomValidationCallback = (mensaje, certificado, cadena, errores) => true
    });

var app = builder.Build();

app.UseDeveloperExceptionPage();
app.UseSwagger();
app.UseSwaggerUI();

var cs = app.Configuration.GetConnectionString("Sql")!;
var pasarelaUrl = app.Configuration["Pasarela:Url"];
var pasarelaApiKey = app.Configuration["Pasarela:ApiKey"];

app.MapGet("/health", () => Results.Ok(new { estado = "ok", servicio = "payments" }));

// ------------------------------------------------------------ registrar cobro
app.MapPost("/api/payments/pagos", async (SolicitudPago req, IHttpClientFactory http, ILogger<Program> log) =>
{
    log.LogInformation("Procesando pago {@Solicitud}", req);

    var estado = "Aprobado";
    var respuesta = "SIMULADO";

    if (!string.IsNullOrEmpty(pasarelaUrl))
    {
        var cliente = http.CreateClient("pasarela");
        using var mensaje = new HttpRequestMessage(HttpMethod.Post, pasarelaUrl)
        {
            Content = JsonContent.Create(new
            {
                comercio = "ANDES-MARKET",
                referencia = req.PedidoId,
                tarjeta = req.NumeroTarjeta,
                cvv = req.Cvv,
                monto = req.Monto
            })
        };
        mensaje.Headers.Add("X-Api-Key", pasarelaApiKey);
        var r = await cliente.SendAsync(mensaje);
        estado = r.IsSuccessStatusCode ? "Aprobado" : "Rechazado";
        respuesta = await r.Content.ReadAsStringAsync();
    }
    else if (req.NumeroTarjeta.EndsWith("0000"))
    {
        // Modo simulado: tarjetas terminadas en 0000 se rechazan
        estado = "Rechazado";
    }

    using (var cn = new SqlConnection(cs))
    {
        await cn.OpenAsync();
        using var cmd = new SqlCommand(
            "INSERT INTO pag.Pagos (PedidoId, NumeroTarjeta, Cvv, Monto, Estado, Respuesta) " +
            "VALUES (@pedido, @tarjeta, @cvv, @monto, @estado, @respuesta)", cn);
        cmd.Parameters.AddWithValue("@pedido", req.PedidoId);
        cmd.Parameters.AddWithValue("@tarjeta", req.NumeroTarjeta);
        cmd.Parameters.AddWithValue("@cvv", req.Cvv);
        cmd.Parameters.AddWithValue("@monto", req.Monto);
        cmd.Parameters.AddWithValue("@estado", estado);
        cmd.Parameters.AddWithValue("@respuesta", respuesta);
        await cmd.ExecuteNonQueryAsync();
    }

    return estado == "Aprobado"
        ? Results.Ok(new { estado })
        : Results.Json(new { estado }, statusCode: StatusCodes.Status402PaymentRequired);
});

// --------------------------------------------- webhook de la pasarela externa
// La pasarela llama a esta URL pública cuando confirma o revierte un cobro.
app.MapPost("/api/payments/webhook/pasarela", async (ResultadoPasarela req, ILogger<Program> log) =>
{
    log.LogInformation("Webhook de pasarela: pedido {PedidoId} -> {Estado}", req.Referencia, req.Estado);

    using var cn = new SqlConnection(cs);
    await cn.OpenAsync();

    using (var cmd = new SqlCommand("UPDATE pag.Pagos SET Estado = @estado WHERE PedidoId = @pedido", cn))
    {
        cmd.Parameters.AddWithValue("@estado", req.Estado);
        cmd.Parameters.AddWithValue("@pedido", req.Referencia);
        await cmd.ExecuteNonQueryAsync();
    }

    // Actualiza directamente el pedido en el esquema de orders
    var estadoPedido = req.Estado == "Aprobado" ? "Pagado" : "Rechazado";
    using (var cmd = new SqlCommand("UPDATE ped.Pedidos SET Estado = @estado WHERE Id = @pedido", cn))
    {
        cmd.Parameters.AddWithValue("@estado", estadoPedido);
        cmd.Parameters.AddWithValue("@pedido", req.Referencia);
        await cmd.ExecuteNonQueryAsync();
    }

    return Results.Ok(new { recibido = true });
});

// ---------------------------------------------------- consulta (backoffice)
app.MapGet("/api/payments/pagos/{pedidoId:int}", async (int pedidoId) =>
{
    var pagos = new List<object>();
    using var cn = new SqlConnection(cs);
    await cn.OpenAsync();
    using var cmd = new SqlCommand(
        "SELECT Id, PedidoId, NumeroTarjeta, Monto, Estado, Fecha FROM pag.Pagos WHERE PedidoId = @pedido", cn);
    cmd.Parameters.AddWithValue("@pedido", pedidoId);
    using var rd = await cmd.ExecuteReaderAsync();
    while (await rd.ReadAsync())
        pagos.Add(new
        {
            id = rd.GetInt32(0),
            pedidoId = rd.GetInt32(1),
            numeroTarjeta = rd.GetString(2),
            monto = rd.GetDecimal(3),
            estado = rd.GetString(4),
            fecha = rd.GetDateTime(5)
        });

    return Results.Ok(pagos);
});

app.Run();

record SolicitudPago(int PedidoId, string NumeroTarjeta, string Cvv, decimal Monto);
record ResultadoPasarela(int Referencia, string Estado, string? Firma);
