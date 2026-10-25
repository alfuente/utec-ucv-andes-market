namespace Web.Models;

public record Producto(int Id, string Nombre, string Descripcion, decimal Precio, int Stock);

public record Resena(int Id, int ProductoId, string Autor, string Texto, DateTime Fecha);

public record Pedido(int Id, int UsuarioId, decimal Total, string Estado, DateTime Fecha, string DireccionEnvio);

public record ItemPedido(int ProductoId, int Cantidad, decimal PrecioUnitario);

public record PedidoConItems(Pedido Pedido, List<ItemPedido> Items);

public record Documento(int Id, int PedidoId, string NombreArchivo, string Ruta, DateTime Fecha);

public record RespuestaLogin(string Token, string Rol, string Nombre);

public class ProductoVista
{
    public Producto Producto { get; set; } = default!;
    public List<Resena> Resenas { get; set; } = new();
}

public class PedidoVista
{
    public PedidoConItems Detalle { get; set; } = default!;
    public List<Documento> Documentos { get; set; } = new();
    public string? Mensaje { get; set; }
}
