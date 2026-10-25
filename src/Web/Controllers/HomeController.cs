using Microsoft.AspNetCore.Mvc;
using Web.Models;

namespace Web.Controllers;

public class HomeController : ControladorBase
{
    public HomeController(IHttpClientFactory http) : base(http) { }

    public async Task<IActionResult> Index(string? buscar)
    {
        var url = "/api/catalog/productos";
        if (!string.IsNullOrWhiteSpace(buscar))
            url += "?buscar=" + Uri.EscapeDataString(buscar);

        var productos = await Api().GetFromJsonAsync<List<Producto>>(url) ?? new List<Producto>();
        ViewBag.Buscar = buscar;
        return View(productos);
    }

    public async Task<IActionResult> Producto(int id)
    {
        var api = Api();
        var producto = await api.GetFromJsonAsync<Producto>($"/api/catalog/productos/{id}");
        if (producto is null)
            return NotFound();

        var resenas = await api.GetFromJsonAsync<List<Resena>>($"/api/catalog/productos/{id}/resenas")
                      ?? new List<Resena>();
        return View(new ProductoVista { Producto = producto, Resenas = resenas });
    }

    [HttpPost]
    public async Task<IActionResult> Resena(int id, string texto)
    {
        if (!Autenticado)
            return RedirectToAction("Login", "Cuenta", new { returnUrl = $"/Home/Producto/{id}" });

        await Api().PostAsJsonAsync($"/api/catalog/productos/{id}/resenas", new { texto });
        return RedirectToAction(nameof(Producto), new { id });
    }
}
