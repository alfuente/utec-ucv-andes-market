-- =============================================================================
-- Andes Market · base de datos de laboratorio (SINTÉTICA)
-- Una sola base "andesmarket" con un esquema por microservicio.
-- Todos los servicios usan el mismo login SQL (ver docker-compose / ConfigMap).
-- =============================================================================
IF DB_ID('andesmarket') IS NULL CREATE DATABASE andesmarket;
GO
-- Login único para todos los microservicios
IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = 'andes_app')
    CREATE LOGIN andes_app WITH PASSWORD = 'AndesApp#2026', CHECK_POLICY = OFF;
GO
USE andesmarket;
GO
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'andes_app')
BEGIN
    CREATE USER andes_app FOR LOGIN andes_app;
    ALTER ROLE db_owner ADD MEMBER andes_app;
END
GO
IF SCHEMA_ID('seg') IS NULL EXEC('CREATE SCHEMA seg');
IF SCHEMA_ID('cat') IS NULL EXEC('CREATE SCHEMA cat');
IF SCHEMA_ID('ped') IS NULL EXEC('CREATE SCHEMA ped');
IF SCHEMA_ID('pag') IS NULL EXEC('CREATE SCHEMA pag');
IF SCHEMA_ID('doc') IS NULL EXEC('CREATE SCHEMA doc');
IF SCHEMA_ID('ntf') IS NULL EXEC('CREATE SCHEMA ntf');
GO

-- ----------------------------------------------------------------- identidad
IF OBJECT_ID('seg.Usuarios') IS NULL
CREATE TABLE seg.Usuarios (
    Id            INT IDENTITY(1,1) PRIMARY KEY,
    Email         NVARCHAR(200) NOT NULL UNIQUE,
    Nombre        NVARCHAR(200) NOT NULL,
    PasswordHash  NVARCHAR(128) NOT NULL,      -- SHA-256 en hexadecimal, sin sal
    Rol           NVARCHAR(30)  NOT NULL DEFAULT 'cliente',
    ResetToken    NVARCHAR(20)  NULL,
    CreadoEn      DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- ------------------------------------------------------------------ catálogo
IF OBJECT_ID('cat.Productos') IS NULL
CREATE TABLE cat.Productos (
    Id           INT IDENTITY(1,1) PRIMARY KEY,
    Nombre       NVARCHAR(200)  NOT NULL,
    Descripcion  NVARCHAR(1000) NOT NULL,
    Precio       DECIMAL(10,2)  NOT NULL,
    Stock        INT            NOT NULL
);
IF OBJECT_ID('cat.Resenas') IS NULL
CREATE TABLE cat.Resenas (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    ProductoId  INT           NOT NULL REFERENCES cat.Productos(Id),
    Autor       NVARCHAR(200) NOT NULL,
    Texto       NVARCHAR(MAX) NOT NULL,
    Fecha       DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- ------------------------------------------------------------------- pedidos
IF OBJECT_ID('ped.Pedidos') IS NULL
CREATE TABLE ped.Pedidos (
    Id              INT IDENTITY(1,1) PRIMARY KEY,
    UsuarioId       INT            NOT NULL,
    Total           DECIMAL(10,2)  NOT NULL,
    Estado          NVARCHAR(30)   NOT NULL,
    Fecha           DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME(),
    DireccionEnvio  NVARCHAR(300)  NOT NULL
);
IF OBJECT_ID('ped.DetallePedido') IS NULL
CREATE TABLE ped.DetallePedido (
    Id              INT IDENTITY(1,1) PRIMARY KEY,
    PedidoId        INT           NOT NULL REFERENCES ped.Pedidos(Id),
    ProductoId      INT           NOT NULL,
    Cantidad        INT           NOT NULL,
    PrecioUnitario  DECIMAL(10,2) NOT NULL
);
GO

-- --------------------------------------------------------------------- pagos
IF OBJECT_ID('pag.Pagos') IS NULL
CREATE TABLE pag.Pagos (
    Id             INT IDENTITY(1,1) PRIMARY KEY,
    PedidoId       INT            NOT NULL,
    NumeroTarjeta  NVARCHAR(30)   NOT NULL,   -- número completo de la tarjeta
    Cvv            NVARCHAR(4)    NULL,
    Monto          DECIMAL(10,2)  NOT NULL,
    Estado         NVARCHAR(30)   NOT NULL,
    Respuesta      NVARCHAR(MAX)  NULL,
    Fecha          DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- ---------------------------------------------------------------- documentos
IF OBJECT_ID('doc.Documentos') IS NULL
CREATE TABLE doc.Documentos (
    Id             INT IDENTITY(1,1) PRIMARY KEY,
    PedidoId       INT            NOT NULL,
    UsuarioId      INT            NOT NULL,
    NombreArchivo  NVARCHAR(260)  NOT NULL,
    Ruta           NVARCHAR(500)  NOT NULL,
    Fecha          DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- ------------------------------------------------------------ notificaciones
IF OBJECT_ID('ntf.Suscripciones') IS NULL
CREATE TABLE ntf.Suscripciones (
    Id          INT IDENTITY(1,1) PRIMARY KEY,
    UsuarioId   INT            NOT NULL,
    WebhookUrl  NVARCHAR(500)  NOT NULL,
    Fecha       DATETIME2      NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- ======================================================== datos sintéticos
IF NOT EXISTS (SELECT 1 FROM seg.Usuarios)
BEGIN
    -- Claves: admin = Admin123!  ana = Ana2026!  luis = Luis2026!  rosa = Rosa2026!
    INSERT INTO seg.Usuarios (Email, Nombre, PasswordHash, Rol) VALUES
     ('admin@andesmarket.local', 'Administrador', '3EB3FE66B31E3B4D10FA70B5CAD49C7112294AF6AE4E476A1C405155D45AA121', 'admin'),
     ('ana@cliente.pe',          'Ana Quispe',    'D0E535823416AEAA94BE9C9AF28EB4E80298E87EC1522E1D431E2915457BDDE0', 'cliente'),
     ('luis@cliente.pe',         'Luis Ramos',    'C45B99690DF2960478649C4A01203685CA3813785CF192B69596730595A3BE76', 'cliente'),
     ('rosa@andesmarket.local',  'Rosa Huamán',   'DC359B55BE4DCDCC726C83285EE751DC43E45E114ECE1154683CD2D2467F1D3F', 'backoffice');
END
GO
IF NOT EXISTS (SELECT 1 FROM cat.Productos)
BEGIN
    INSERT INTO cat.Productos (Nombre, Descripcion, Precio, Stock) VALUES
     ('Café de Chanchamayo 500 g', 'Café tostado en grano, cosecha 2026', 39.90, 120),
     ('Chompa de alpaca',          'Tejida a mano, talla M',               189.00, 35),
     ('Quinua orgánica 1 kg',      'Quinua blanca de Puno',                 18.50, 300),
     ('Cacao 70 % 100 g',          'Chocolate bitter de Cusco',             12.90, 250),
     ('Pisco quebranta 750 ml',    'Ica, destilado artesanal',              65.00, 80);
    INSERT INTO cat.Resenas (ProductoId, Autor, Texto) VALUES
     (1, 'Ana Quispe', 'Muy buen aroma, llegó en dos días.'),
     (2, 'Luis Ramos', 'Abriga bastante, recomendada.');
END
GO
IF NOT EXISTS (SELECT 1 FROM ped.Pedidos)
BEGIN
    INSERT INTO ped.Pedidos (UsuarioId, Total, Estado, DireccionEnvio) VALUES
     (2, 79.80,  'Pagado', 'Av. Arequipa 1234, Lima'),
     (3, 189.00, 'Pagado', 'Calle Mercaderes 456, Arequipa'),
     (2, 37.00,  'Pendiente', 'Av. Arequipa 1234, Lima');
    INSERT INTO ped.DetallePedido (PedidoId, ProductoId, Cantidad, PrecioUnitario) VALUES
     (1, 1, 2, 39.90), (2, 2, 1, 189.00), (3, 3, 2, 18.50);
    INSERT INTO pag.Pagos (PedidoId, NumeroTarjeta, Cvv, Monto, Estado, Respuesta) VALUES
     (1, '4111111111111111', '123', 79.80,  'Aprobado', 'SIMULADO'),
     (2, '5500000000000004', '456', 189.00, 'Aprobado', 'SIMULADO');
END
GO
