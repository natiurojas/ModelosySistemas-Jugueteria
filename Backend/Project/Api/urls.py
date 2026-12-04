from django.contrib import admin
from django.urls import path, include
from .models import *
from .views import *
from rest_framework import routers

router = routers.DefaultRouter()
#router.register('carrito',ViewCarrito)
#router.register("promociones", ViewPromociones)

urlpatterns = [
    path('', Home, name="Home"),
    path('Productos/', Productos, name="Productos"),
    path('AnadirProd/', AnadirProducto, name="AnadirProd"),
    path('ModificarProd/<id>/', ModificarProducto, name="ModificarProd"),
    path('Carrito/', VerCarrito, name="VerCarrito"),
    path('AgregarAlCarrito/<id>/', AgregarAlCarrito, name="AgregarAlCarrito"),
    path('EliminarDelCarrito/<id>/', EliminarDelCarrito, name="EliminarDelCarrito"),
    path('api/', include(router.urls)),
    path('api/prueba/', prueba, name="prueba"),
    path("api/login/", LoginView.as_view()),
    path("api/register/", RegisterView.as_view()),
    path("api/carrito/", ViewCarrito.as_view()),
    path("api/productos/por-codigo/<str:codigo>/", ProductoPorCodigoBarras, name="producto_por_codigo_barras"),
    path("api/productos/", AndroidProductos, name="android_productos"),
    path("api/productos/<int:pk>/", AndroidProductoDetalle, name="android_producto_detalle"),
    path("api/ventas/", AndroidVentas, name="android_ventas"),
    path("api/ventas/<int:pk>/", AndroidVentaDetalle, name="android_venta_detalle"),
    path("api/admin/usuarios/", AdminUsuariosView.as_view(), name="admin_usuarios"),
    path("api/admin/sucursales/", AdminSucursalesView.as_view(), name="admin_sucursales"),
    path("api/admin/cajas/", AdminCajasView.as_view(), name="admin_cajas"),
]
from .views import AdminUsuarioDetalleView, AdminSucursalDetalleView, AdminCajaDetalleView
urlpatterns += [
    path("api/admin/usuarios/<int:pk>/", AdminUsuarioDetalleView.as_view(), name="admin_usuario_detalle"),
    path("api/admin/sucursales/<int:pk>/", AdminSucursalDetalleView.as_view(), name="admin_sucursal_detalle"),
    path("api/admin/cajas/<int:pk>/", AdminCajaDetalleView.as_view(), name="admin_caja_detalle"),
]

urlpatterns += [
    path("api/gerente/configuracion/", GerenteConfiguracionView.as_view(), name="gerente_configuracion"),
    path("api/gerente/reportes/", GerenteReportesView.as_view(), name="gerente_reportes"),
]


# Endpoints del punto de venta para cajeros y app móvil lectora.
from .views import CajeroCajas, CajeroAbrirCaja, CajeroCerrarCaja, CajeroScannerEnviar, CajeroScannerSiguiente
urlpatterns += [
    path("api/cajero/cajas/", CajeroCajas, name="cajero_cajas"),
    path("api/cajero/cajas/<int:caja_id>/abrir/", CajeroAbrirCaja, name="cajero_abrir_caja"),
    path("api/cajero/cajas/<int:caja_id>/cerrar/", CajeroCerrarCaja, name="cajero_cerrar_caja"),
    path("api/cajero/cajas/<int:caja_id>/escaner/siguiente/", CajeroScannerSiguiente, name="cajero_scanner_siguiente"),
    path("api/cajero/escaner/<str:scanner_token>/", CajeroScannerEnviar, name="cajero_scanner_enviar"),
]

from .pos_extra import crear_voucher, validar_voucher, crear_achique, cerrar_caja_con_arqueo, informes_cierre_caja, emitir_nota_credito, listar_achiques_caja
urlpatterns += [
    path("api/admin/cajas/<int:caja_id>/achiques/", listar_achiques_caja, name="admin_caja_achiques"),
    path("api/cajero/vouchers/crear/", crear_voucher, name="cajero_crear_voucher"),
    path("api/cajero/vouchers/validar/", validar_voucher, name="cajero_validar_voucher"),
    path("api/cajero/cajas/<int:caja_id>/achiques/", crear_achique, name="cajero_crear_achique"),
    path("api/cajero/cajas/<int:caja_id>/cerrar-arqueo/", cerrar_caja_con_arqueo, name="cajero_cerrar_arqueo"),
    path("api/cajero/cajas/<int:caja_id>/informes-cierre/", informes_cierre_caja, name="cajero_informes_cierre"),
    path("api/cajero/cajas/<int:caja_id>/ventas/<int:factura_id>/nota-credito/", emitir_nota_credito, name="cajero_nota_credito"),
]
