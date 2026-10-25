using Microsoft.AspNetCore.Mvc;
using Web.Models;

namespace Web.Controllers;

public class PedidosController : ControladorBase
{
    public PedidosController(IHttpClientFactory http) : base(http) { }

    public async Task<IActionResult> Index()
    {
        if (!Autenticado)
            return RedirectToAction("Login", "Cuenta", new { returnUrl = "/Pedidos" });

        var pedidos = await Api().GetFromJsonAsync<List<Pedido>>("/api/orders/pedidos") ?? new List<Pedido>();
        return View(pedidos);
    }

    public async Task<IActionResult> Detalle(int id, string? mensaje)
    {
        if (!Autenticado)
            return RedirectToAction("Login", "Cuenta", new { returnUrl = $"/Pedidos/Detalle/{id}" });

        var api = Api();
        var detalle = await api.GetFromJsonAsync<PedidoConItems>($"/api/orders/pedidos/{id}");
        if (detalle is null)
            return NotFound();

        var documentos = await api.GetFromJsonAsync<List<Documento>>($"/api/documents/pedidos/{id}")
                         ?? new List<Documento>();
        return View(new PedidoVista { Detalle = detalle, Documentos = documentos, Mensaje = mensaje });
    }

    [HttpPost]
    public async Task<IActionResult> Crear(int productoId, int cantidad, decimal precioUnitario,
        string direccion, string numeroTarjeta, string cvv)
    {
        if (!Autenticado)
            return RedirectToAction("Login", "Cuenta", new { returnUrl = $"/Home/Producto/{productoId}" });

        var pedido = new
        {
            items = new[] { new { productoId, cantidad, precioUnitario } },
            direccionEnvio = direccion,
            numeroTarjeta,
            cvv
        };
        var resp = await Api().PostAsJsonAsync("/api/orders/pedidos", pedido);
        resp.EnsureSuccessStatusCode();

        var creado = await resp.Content.ReadFromJsonAsync<PedidoCreado>();
        return RedirectToAction(nameof(Detalle), new { id = creado!.PedidoId, mensaje = $"Pedido registrado: {creado.Estado}" });
    }

    [HttpPost]
    public async Task<IActionResult> SubirDocumento(int pedidoId, IFormFile archivo)
    {
        using var contenido = new MultipartFormDataContent();
        contenido.Add(new StringContent(pedidoId.ToString()), "pedidoId");
        contenido.Add(new StreamContent(archivo.OpenReadStream()), "archivo", archivo.FileName);

        var resp = await Api().PostAsync("/api/documents/documentos", contenido);
        var mensaje = resp.IsSuccessStatusCode ? "Documento adjuntado" : "No se pudo adjuntar el documento";
        return RedirectToAction(nameof(Detalle), new { id = pedidoId, mensaje });
    }

    public async Task<IActionResult> Descargar(string ruta)
    {
        var resp = await Api().GetAsync($"/api/documents/descargar?ruta={Uri.EscapeDataString(ruta)}");
        if (!resp.IsSuccessStatusCode)
            return NotFound();

        var bytes = await resp.Content.ReadAsByteArrayAsync();
        return File(bytes, "application/octet-stream", Path.GetFileName(ruta));
    }

    private record PedidoCreado(int PedidoId, decimal Total, string Estado);
}
