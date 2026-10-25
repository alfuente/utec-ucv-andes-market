using Microsoft.AspNetCore.Mvc;
using Web.Models;

namespace Web.Controllers;

public class AdminController : ControladorBase
{
    public AdminController(IHttpClientFactory http) : base(http) { }

    public async Task<IActionResult> Index()
    {
        if (Rol != "admin" && Rol != "backoffice")
            return RedirectToAction("Index", "Home");

        var api = Api();
        api.DefaultRequestHeaders.Add("X-Rol", Rol);
        var pedidos = await api.GetFromJsonAsync<List<Pedido>>("/api/orders/admin/pedidos") ?? new List<Pedido>();
        return View(pedidos);
    }
}
