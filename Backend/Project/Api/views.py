from django.shortcuts import render, get_object_or_404, redirect
from django.contrib.auth.models import User
from .models import *
from django.contrib.auth.decorators import permission_required, login_required
from .serializers import *
from rest_framework import viewsets, generics
from rest_framework.views import APIView
from rest_framework.decorators import api_view
from rest_framework.response import Response
from django.contrib.auth import authenticate, login
from rest_framework.authtoken.models import Token
from rest_framework import status
from rest_framework.response import Response
from rest_framework.permissions import AllowAny, IsAuthenticated

# Para poder recuperar los productos del carrito del usuario es asi:
# carrito = Carrito.objects.get(user=request.user)
# for item in carrito.items.all():
#     print(item.producto.nombre)
#     print(item.cantidad)

def Home(request):
    return render(request, "Pages/Home.html")

def Productos(request):
    productos = Producto.objects.all()
    return render(request,'Pages/Productos.html', {"prods": productos})

@permission_required('Api.add_producto')
def AnadirProducto(request):
    if request.method == 'POST':
        nombre = request.POST.get('nombre')
        descripcion = request.POST.get('descripcion')
        precio = request.POST.get('precio')
        stock = request.POST.get('stock', 0)
        imagen = request.FILES.get('imagen')
        
        producto = Producto(
            nombre=nombre,
            descripcion=descripcion,
            precio=precio,
            stock=stock,
            imagen=imagen
        )
        producto.save()
        return redirect('Productos')
    return render(request, "Pages/FormProd.html")

@permission_required('Api.change_producto')
def ModificarProducto(request, id):
    producto = get_object_or_404(Producto, id=id)
    if request.method == 'POST':
        if 'eliminar' in request.POST:
            producto.delete()
            return redirect('Productos')
        producto.nombre = request.POST.get('nombre')
        producto.descripcion = request.POST.get('descripcion')
        producto.precio = request.POST.get('precio')
        producto.stock = request.POST.get('stock', producto.stock)
        if 'imagen' in request.FILES:
            producto.imagen = request.FILES['imagen']
        producto.save()
        return redirect('Productos')
    return render(request, "Pages/FormProd.html", {"producto": producto})

@login_required
def VerCarrito(request):
    carrito, _ = Carrito.objects.get_or_create(user=request.user)
    items = carrito.items.all()
    total = sum(item.producto.precio * item.cantidad for item in items)
    return render(request, "Pages/Carrito.html", {"items": items, "total": total})

@login_required
def AgregarAlCarrito(request, id):
    producto = get_object_or_404(Producto, id=id)
    carrito, _ = Carrito.objects.get_or_create(user=request.user)
    item, created = CarritoItem.objects.get_or_create(carrito=carrito, producto=producto, defaults={'cantidad': 1})
    if not created:
        item.cantidad += 1
        item.save()
    return redirect(request.META.get('HTTP_REFERER', 'VerCarrito'))

@login_required
def EliminarDelCarrito(request, id):
    item = get_object_or_404(CarritoItem, id=id, carrito__user=request.user)
    item.delete()
    return redirect('VerCarrito')

class ViewProductos(viewsets.ModelViewSet):
    queryset = Producto.objects.all()
    serializer_class = SerializersProducto

class ViewCarrito(viewsets.ModelViewSet):
    serializer_class = SerializerCarrito
    def get_queryset(self):
        return Carrito.objects.filter(usuario=self.request.user)

class ViewPromociones(viewsets.ModelViewSet):
    queryset = Promocion.objects.all()
    serializer_class = SerializerPromocion

@api_view(['GET'])
def prueba(request):
    return Response({
        "msj": "aqui tiene profe, dejeme mimir porfa",
        "imagen": request.build_absolute_uri('/Media/prueba.jpeg')
    })

class ViewCarrito(APIView):
    permission_classes = [IsAuthenticated]
    def get(self, request):
        carrito = Carrito.objects.get(user=request.user)
        serializer = SerializerCarrito(carrito)
        return Response(serializer.data)

class RegisterView(generics.CreateAPIView):
    serializer_class = RegisterSerializer
    permission_classes = [AllowAny]

class LoginView(APIView):
    permission_classes = [AllowAny]
    def post(self, request):
        # El login se hace solo con email. El campo `username` ya no se acepta.
        email = str(request.data.get("email") or "").strip().lower()
        password = request.data.get("password")
        if not email:
            return Response(
                {"error": "El email es obligatorio"},
                status=status.HTTP_400_BAD_REQUEST
            )
        user_by_email = User.objects.filter(email__iexact=email).first()
        user = authenticate(username=user_by_email.username, password=password) if user_by_email else None
        if not user:
            # Compatibilidad con cuentas creadas antes del registro por email,
            # donde el correo se guardaba también como username.
            user = authenticate(username=email, password=password)
        if not user:
            return Response(
                {"error":"Credenciales incorrectas"},
                status=status.HTTP_401_UNAUTHORIZED
            )
        token, _ = Token.objects.get_or_create(user=user)
        try:
            role = user.perfil_sistema.rol
        except PerfilSistema.DoesNotExist:
            role = "administrador" if user.is_staff or user.is_superuser else "cajero"
        return Response({
            "mensaje": "Login correcto",
            "usuario": user.email or user.username,
            "token": token.key,
            "role": role
        })

# API administrativa para la aplicación Android. Solo el personal administrador
# autenticado puede crear usuarios, sucursales y cajas.
from django.db import connection
from django.utils.dateparse import parse_time
from rest_framework.permissions import IsAdminUser
from rest_framework.authtoken.models import Token
from .models import PerfilSistema, SucursalComercio, CajaVenta
from .serializers import AdminUserSerializer, SucursalSerializer, CajaVentaSerializer

class AdminUsuariosView(generics.ListCreateAPIView):
    serializer_class = AdminUserSerializer
    permission_classes = [IsAdminUser]
    queryset = User.objects.all().order_by("username")
    def get(self, request, *args, **kwargs):
        rows=[]
        for user in self.get_queryset():
            perfil=getattr(user, "perfil_sistema", None)
            rows.append({"id":user.id,"username":user.username,"email":user.email,"role":perfil.rol if perfil else ("administrador" if user.is_staff or user.is_superuser else "cajero")})
        return Response(rows)

class AdminSucursalesView(generics.ListCreateAPIView):
    serializer_class = SucursalSerializer
    permission_classes = [IsAdminUser]
    queryset = SucursalComercio.objects.all().order_by("nombre")

class AdminCajasView(generics.ListCreateAPIView):
    serializer_class = CajaVentaSerializer
    permission_classes = [IsAdminUser]
    queryset = CajaVenta.objects.select_related("sucursal", "cajero").all()

@api_view(["GET"])
def ProductoPorCodigoBarras(request, codigo):
    # Usa la tabla `productos` del dump SQL original (columna `codigo_barra`).
    with connection.cursor() as cursor:
        cursor.execute("SELECT id, descripcion, precio_final, stock, codigo_barra, familia FROM productos WHERE codigo_barra = %s AND activo = 1 LIMIT 1", [codigo])
        row = cursor.fetchone()
    if not row:
        return Response({"detail": "Producto no encontrado"}, status=status.HTTP_404_NOT_FOUND)
    return Response({"id": row[0], "nombre": row[1] or "Producto", "descripcion": row[1] or "", "precio": float(row[2] or 0), "stock": int(row[3] or 0), "codigo_barra": row[4], "categoria": row[5] or ""})

# API REST para Android: las tablas de productos, facturas y factura_detalle
# pertenecen al dump SQL original, no a los modelos de ejemplo del carrito.
from django.db import transaction
from django.utils import timezone
from rest_framework.permissions import IsAuthenticated
from rest_framework.decorators import api_view, permission_classes
from rest_framework.response import Response
from rest_framework import status


def _product_dict(row):
    return {"id": int(row[0]), "nombre": row[1] or "Producto", "descripcion": row[1] or "",
            "precio": float(row[2] or 0), "stock": int(row[3] or 0), "codigo_barra": row[4],
            "categoria": row[5] or ""}


PRODUCTOS_POR_PAGINA = 50
PRODUCTOS_POR_PAGINA_MAX = 200


def _int_param(value, default, minimum, maximum=None):
    """Convierte un query param a entero acotado, con valor por defecto seguro."""
    try:
        number = int(value)
    except (TypeError, ValueError):
        return default
    number = max(minimum, number)
    if maximum is not None:
        number = min(number, maximum)
    return number


@api_view(["GET", "POST"])
def AndroidProductos(request):
    if request.method == "GET":
        q = (request.query_params.get("search") or "").strip()
        limit = _int_param(request.query_params.get("limit"), PRODUCTOS_POR_PAGINA, 1, PRODUCTOS_POR_PAGINA_MAX)
        offset = _int_param(request.query_params.get("offset"), 0, 0)

        where = "activo=1"
        params = []
        if q:
            like = f"%{q}%"
            where += " AND (descripcion LIKE %s OR codigo LIKE %s OR codigo_barra LIKE %s OR CAST(id AS CHAR) LIKE %s)"
            params = [like, like, like, like]

        with connection.cursor() as cursor:
            cursor.execute(f"SELECT COUNT(*) FROM productos WHERE {where}", params)
            total = int(cursor.fetchone()[0] or 0)
            cursor.execute(
                f"SELECT id, descripcion, precio_final, stock, codigo_barra, familia "
                f"FROM productos WHERE {where} ORDER BY descripcion, id LIMIT %s OFFSET %s",
                params + [limit, offset],
            )
            rows = cursor.fetchall()

        # Se mantiene el formato List<ApiProduct>; el total viaja en un header
        # para que los clientes puedan paginar sin descargar todo el catálogo.
        response = Response([_product_dict(r) for r in rows])
        response["X-Total-Count"] = str(total)
        response["X-Limit"] = str(limit)
        response["X-Offset"] = str(offset)
        return response
    if not request.user.is_authenticated:
        return Response({"detail":"Autenticación requerida"}, status=401)
    if not (request.user.is_staff or request.user.is_superuser or getattr(getattr(request.user, "perfil_sistema", None), "rol", "") in ["administrador", "gerente", "deposito"]):
        return Response({"detail":"No tenés permisos para administrar productos"}, status=403)
    data = request.data
    print("\n========== REGISTRO PRODUCTO ==========")
    print("DATA COMPLETA:", data)
    print("codigo_barra:", data.get("codigo_barra"))
    print("codigo_barras:", data.get("codigo_barras"))
    print("=======================================\n")

    nombre = str(data.get("descripcion", data.get("nombre", ""))).strip()

    codigo_barra = str(
        data.get("codigo_barra") or ""
    ).strip()

    if not codigo_barra:
        return Response(
            {"detail": "El código de barras es obligatorio."},
            status=400
        )

    if len(codigo_barra) > 50:
        return Response(
            {"detail": "El código de barras no puede superar los 50 caracteres."},
            status=400
        )

    try:
        precio = float(data.get("precio_final", data.get("precio", 0)))
    except (TypeError, ValueError):
        return Response({"detail": "Precio inválido"}, status=400)

    try:
        stock = int(data.get("stock", 0))
    except (TypeError, ValueError):
        return Response({"detail": "Stock inválido"}, status=400)

    if not nombre or precio < 0 or stock < 0:
        return Response(
            {"detail": "Nombre, precio y stock válidos son obligatorios"},
            status=400
        )   

    with connection.cursor() as cursor:

        cursor.execute(
            """
            INSERT INTO productos
            (descripcion, precio_final, stock, familia, activo, codigo_barra)
            VALUES (%s, %s, %s, %s, 1, %s)
            """,
            [
                nombre,
                precio,
                stock,
                data.get("familia", "JUGUETE"),
                codigo_barra
            ]
        )

        pid = cursor.lastrowid

        cursor.execute(
            """
            SELECT id, descripcion, precio_final, stock, codigo_barra, familia
            FROM productos
            WHERE id = %s
            """,
            [pid]
        )
        producto = cursor.fetchone()
        print("\n========== PRODUCTO GUARDADO ==========")
        print("ID:", producto[0])
        print("DESCRIPCION:", producto[1])
        print("CODIGO BARRA:", producto[2])
        print("=======================================\n")
        return Response(_product_dict(cursor.fetchone()), status=201)

@api_view(["GET", "PATCH", "PUT", "DELETE"])
@permission_classes([IsAuthenticated])
def AndroidProductoDetalle(request, pk):
    if request.method == "GET":
        # Consulta puntual: evita tener que pedir/buscar en todo el listado.
        with connection.cursor() as cursor:
            cursor.execute("SELECT id, descripcion, precio_final, stock, codigo_barra, familia FROM productos WHERE id=%s AND activo=1", [pk])
            row = cursor.fetchone()
        if not row:
            return Response({"detail": "Producto no encontrado"}, status=404)
        return Response(_product_dict(row))
    if not (request.user.is_staff or request.user.is_superuser or getattr(getattr(request.user, "perfil_sistema", None), "rol", "") in ["administrador", "gerente", "deposito"]):
        return Response({"detail":"No tenés permisos para administrar productos"}, status=403)
    with connection.cursor() as cursor:
        cursor.execute("SELECT id, descripcion, precio_final, stock, codigo_barra, familia FROM productos WHERE id=%s AND activo=1", [pk]); row=cursor.fetchone()
        if not row: return Response({"detail":"Producto no encontrado"}, status=404)
        if request.method == "DELETE":
            cursor.execute("UPDATE productos SET activo=0 WHERE id=%s", [pk]); return Response(status=204)
        data=request.data
        nombre=str(data.get("descripcion", data.get("nombre", row[1] or ""))).strip()
        codigo_barra = str(
            data.get("codigo_barra", row[4] or "")
        ).strip()
        try: precio=float(data.get("precio_final", data.get("precio", row[2] or 0))); stock=int(data.get("stock", row[3] or 0))
        except (TypeError, ValueError): return Response({"detail":"Precio o stock inválido"}, status=400)
        if not codigo_barra:
            return Response(
                {"detail": "El código de barras es obligatorio"},
                status=400
            )

        if len(codigo_barra) > 50:
            return Response(
                {"detail": "El código de barras no puede superar los 50 caracteres"},
                status=400
            )
        cursor.execute("""
            UPDATE productos
            SET descripcion=%s,
            precio_final=%s,
            stock=%s,
            familia=%s,
            codigo_barra=%s
            WHERE id=%s
        """, [
            nombre,
            precio,
            stock,
            data.get("familia", row[5] or ""),
            codigo_barra,
            pk
        ])
        cursor.execute("SELECT id, descripcion, precio_final, stock, codigo_barra, familia FROM productos WHERE id=%s", [pk]); return Response(_product_dict(cursor.fetchone()))

@api_view(["POST", "GET"])
@permission_classes([IsAuthenticated])
def AndroidVentas(request):
    if request.method == "POST":
        if "caja_id" in request.data:
            return _crear_venta_cajero(request)
        items=request.data.get("items", [])
        if not items: return Response({"detail":"La venta debe incluir productos"}, status=400)
        username=request.user.username
        # Las tablas de configuración se crean fuera de la transacción de venta.
        with connection.cursor() as setup_cursor:
            _ensure_manager_tables(setup_cursor)
        with transaction.atomic():
            with connection.cursor() as cursor:
                cursor.execute("SELECT id FROM usuarios WHERE usuario=%s AND estado=1 LIMIT 1", [username]); userrow=cursor.fetchone()
                if not userrow: cursor.execute("SELECT id FROM usuarios WHERE estado=1 ORDER BY id LIMIT 1"); userrow=cursor.fetchone()
                cursor.execute("SELECT sucursal_id, caja_id FROM usuarios WHERE id=%s", [userrow[0]] if userrow else [0]); assignment=cursor.fetchone()
                if assignment and assignment[0]:
                    cursor.execute("SELECT id FROM sucursales WHERE id=%s", [assignment[0]])
                else:
                    cursor.execute("SELECT id FROM sucursales ORDER BY id LIMIT 1")
                branch=cursor.fetchone()
                if assignment and assignment[1]:
                    cursor.execute("SELECT id FROM cajas WHERE id=%s", [assignment[1]])
                elif branch:
                    cursor.execute("SELECT id FROM cajas WHERE sucursal_id=%s ORDER BY id LIMIT 1", [branch[0]])
                else:
                    cursor.execute("SELECT id FROM cajas ORDER BY id LIMIT 1")
                cash=cursor.fetchone()
                if not userrow or not branch or not cash: return Response({"detail":"El SQL debe contener al menos un usuario, una sucursal y una caja"}, status=400)
                # Respeta los horarios configurados por Gerencia antes de registrar la venta.
                current_clock = timezone.localtime(timezone.now(), ARGENTINA_TZ).time().strftime("%H:%M:%S")
                cursor.execute("SELECT COALESCE(hora_apertura,'09:00:00'), COALESCE(hora_cierre,'18:00:00') FROM caja_horarios WHERE caja_id=%s", [cash[0]])
                box_hours = cursor.fetchone() or ("09:00:00", "18:00:00")
                if not (str(box_hours[0]) <= current_clock <= str(box_hours[1])):
                    return Response({"detail":f"La caja está fuera de su horario de atención ({str(box_hours[0])[:5]} a {str(box_hours[1])[:5]})"}, status=403)
                cursor.execute("SELECT hora_limite_ventas FROM gerente_configuracion WHERE sucursal_id=%s", [branch[0]])
                sales_limit = cursor.fetchone()
                if sales_limit and current_clock > str(sales_limit[0]):
                    return Response({"detail":f"Se alcanzó la hora límite de ventas ({str(sales_limit[0])[:5]})"}, status=403)
                normalized=[]; total=0.0
                for item in items:
                    try: pid=int(item.get("productId")); qty=int(item.get("quantity"))
                    except (TypeError, ValueError): return Response({"detail":"Producto o cantidad inválida"}, status=400)
                    if qty < 1: return Response({"detail":"La cantidad debe ser mayor a cero"}, status=400)
                    cursor.execute("SELECT id, descripcion, precio_final, stock FROM productos WHERE id=%s AND activo=1 FOR UPDATE", [pid]); p=cursor.fetchone()
                    if not p: return Response({"detail":f"Producto {pid} no encontrado"}, status=400)
                    if int(p[3] or 0) < qty: return Response({"detail":f"Stock insuficiente para {p[1]}"}, status=400)
                    unit=float(p[2] or 0); subtotal=unit*qty; total+=subtotal; normalized.append((p,qty,unit,subtotal))
                cursor.execute("INSERT INTO facturas (tipo, fecha, usuario_id, sucursal_id, caja_id, total, total_sin_ajuste, cobrada, cliente_nombre) VALUES ('PV',%s,%s,%s,%s,%s,%s,1,NULL)", [timezone.now().replace(tzinfo=None), userrow[0], branch[0], cash[0], total, total])
                invoice_id=cursor.lastrowid
                for p,qty,unit,subtotal in normalized:
                    cursor.execute("INSERT INTO factura_detalle (factura_id, producto_id, cantidad, precio_unitario, subtotal) VALUES (%s,%s,%s,%s,%s)", [invoice_id,p[0],qty,unit,subtotal])
                    cursor.execute("UPDATE productos SET stock=stock-%s WHERE id=%s", [qty,p[0]])
                return Response({"id":invoice_id,"date":timezone.now().isoformat(),"total":total,"userId":username,"clientName":"","items":[{"producto_id":p[0],"nombre":p[1],"cantidad":qty,"precio_unitario":unit,"subtotal":subtotal} for p,qty,unit,subtotal in normalized]}, status=201)
    
    # GET: consultar ventas con filtros opcionales.
    try:
        extra_where, date_params = _sales_period_bounds(
            request.query_params
        )

        id_where, id_params = _sales_id_filter(
            request.query_params
        )

    except ValueError as exc:
        return Response(
            {"detail": str(exc)},
            status=status.HTTP_400_BAD_REQUEST
        )

    where_clause = extra_where + id_where
    params = date_params + id_params

    with connection.cursor() as cursor:
        # Cantidad total de ventas que coinciden con los filtros.
        cursor.execute(
            f"SELECT COUNT(*) FROM facturas WHERE 1=1{where_clause}",
            params
        )

        total_count = int(cursor.fetchone()[0] or 0)

        # Obtener las ventas.
        cursor.execute(
            f"""
            SELECT id, fecha, total, usuario_id
            FROM facturas
            WHERE 1=1{where_clause}
            ORDER BY fecha DESC, id DESC
            LIMIT 500
            """,
            params
        )

        rows = cursor.fetchall()
        result = []

        for row in rows:
            cursor.execute(
                """
                SELECT
                    d.producto_id,
                    COALESCE(p.descripcion, 'Producto'),
                    d.cantidad,
                    d.precio_unitario,
                    d.subtotal
                FROM factura_detalle d
                LEFT JOIN productos p ON p.id = d.producto_id
                WHERE d.factura_id = %s
                """,
                [row[0]]
            )

            items = [
                {
                    "producto_id": int(item[0]),
                    "nombre": item[1],
                    "cantidad": int(item[2]),
                    "precio_unitario": float(item[3]),
                    "subtotal": float(item[4])
                }
                for item in cursor.fetchall()
            ]

            fecha = row[1]
            fecha_str = (
                fecha.isoformat()
                if hasattr(fecha, "isoformat")
                else (str(fecha) if fecha else None)
            )

            result.append({
                "id": int(row[0]),
                "date": fecha_str,
                "total": float(row[2]),
                "userId": str(row[3]),
                "clientName": "",
                "items": items
            })

        response = Response(result)
        response["X-Total-Count"] = str(total_count)

        return response

@api_view(["GET"])
@permission_classes([IsAuthenticated])
def AndroidVentaDetalle(request, pk):
    with connection.cursor() as cursor:
        cursor.execute("SELECT id, fecha, total, usuario_id FROM facturas WHERE id=%s", [pk]); row=cursor.fetchone()
        if not row: return Response({"detail":"Factura no encontrada"}, status=404)
        cursor.execute("SELECT d.producto_id, COALESCE(p.descripcion,'Producto'), d.cantidad, d.precio_unitario, d.subtotal FROM factura_detalle d LEFT JOIN productos p ON p.id=d.producto_id WHERE d.factura_id=%s", [pk])
        items=[{"producto_id":int(i[0]),"nombre":i[1],"cantidad":int(i[2]),"precio_unitario":float(i[3]),"subtotal":float(i[4])} for i in cursor.fetchall()]
        return Response({"id":int(row[0]),"date":row[1].isoformat() if row[1] else None,"total":float(row[2]),"userId":str(row[3]),"clientName":"","items":items})

# Override admin branch/cash endpoints to write into the original POS tables,
# so newly configured locations and registers are usable by Android sales.
class AdminSucursalesView(APIView):
    permission_classes = [IsAdminUser]
    def get(self, request):
        with connection.cursor() as cursor:
            cursor.execute("SELECT id, nombre, direccion, rs FROM sucursales ORDER BY id")
            return Response([{"id":r[0],"nombre":r[1] or "","domicilio":r[2] or "","razon_social":r[3] or ""} for r in cursor.fetchall()])
    def post(self, request):
        nombre=str(request.data.get("nombre", "")).strip(); domicilio=str(request.data.get("domicilio", "")).strip(); razon=str(request.data.get("razon_social", "")).strip()
        if not nombre or not domicilio or not razon: return Response({"detail":"Nombre, domicilio y razón social son obligatorios"}, status=400)
        with connection.cursor() as cursor:
            cursor.execute("INSERT INTO sucursales (nombre, direccion, rs) VALUES (%s,%s,%s)", [nombre, domicilio, razon]); sid=cursor.lastrowid
        return Response({"id":sid,"nombre":nombre,"domicilio":domicilio,"razon_social":razon}, status=201)

class AdminCajasView(APIView):
    permission_classes = [IsAdminUser]
    def get(self, request):
        with connection.cursor() as cursor:
            cursor.execute("CREATE TABLE IF NOT EXISTS caja_horarios (caja_id INT NOT NULL PRIMARY KEY, hora_apertura TIME NOT NULL DEFAULT '09:00:00', hora_cierre TIME NOT NULL DEFAULT '18:00:00') ENGINE=InnoDB DEFAULT CHARSET=utf8mb4")
            cursor.execute("""
                SELECT
                    c.id,
                    c.sucursal_id,
                    c.nombre,
                    c.usuario_id,
                    COALESCE(h.hora_apertura, '09:00:00'),
                    COALESCE(h.hora_cierre, '18:00:00'),
                    u.nombre,
                    au.id
                FROM cajas c
                LEFT JOIN caja_horarios h ON h.caja_id = c.id
                LEFT JOIN usuarios u ON u.id = c.usuario_id
                LEFT JOIN auth_user au
                    ON au.username COLLATE utf8mb4_general_ci = u.usuario
                ORDER BY c.id
            """)
            return Response([{"id":r[0],"sucursal":r[1],"nombre":r[2] or "","cajero":r[7] or r[3],"cajero_legacy_id":r[3],"cajero_nombre":r[6] or "","hora_apertura":str(r[4]),"hora_cierre":str(r[5])} for r in cursor.fetchall()])
    def post(self, request):
        try: sucursal=int(request.data.get("sucursal"))
        except (TypeError,ValueError): return Response({"detail":"ID de sucursal inválido"}, status=400)
        nombre=str(request.data.get("nombre", "")).strip(); apertura=str(request.data.get("hora_apertura", "09:00")); cierre=str(request.data.get("hora_cierre", "18:00")); cashier=request.data.get("cajero")
        if not nombre: return Response({"detail":"El nombre de la caja es obligatorio"}, status=400)
        legacy_cashier=None
        if cashier not in (None, "", 0, "0"):
            try: django_user=User.objects.get(pk=int(cashier))
            except (ValueError, User.DoesNotExist): return Response({"detail":"El usuario cajero no existe"}, status=400)
            with connection.cursor() as cursor:
                cursor.execute("SELECT id FROM usuarios WHERE usuario=%s AND estado=1 LIMIT 1", [django_user.username]); found=cursor.fetchone()
            if not found: return Response({"detail":"Creá primero el operador con el mismo nombre de usuario en la tabla usuarios del SQL original"}, status=400)
            legacy_cashier=found[0]
        with connection.cursor() as cursor:
            cursor.execute("SELECT id FROM sucursales WHERE id=%s", [sucursal])
            if not cursor.fetchone(): return Response({"detail":"La sucursal no existe en la base SQL"}, status=400)
            cursor.execute("CREATE TABLE IF NOT EXISTS caja_horarios (caja_id INT NOT NULL PRIMARY KEY, hora_apertura TIME NOT NULL DEFAULT '09:00:00', hora_cierre TIME NOT NULL DEFAULT '18:00:00') ENGINE=InnoDB DEFAULT CHARSET=utf8mb4")
            cursor.execute("INSERT INTO cajas (sucursal_id,nombre,usuario_id) VALUES (%s,%s,%s)", [sucursal,nombre,legacy_cashier]); cid=cursor.lastrowid
            cursor.execute("INSERT INTO caja_horarios (caja_id,hora_apertura,hora_cierre) VALUES (%s,%s,%s)", [cid,apertura,cierre])
        return Response({"id":cid,"sucursal":sucursal,"nombre":nombre,"cajero":legacy_cashier,"hora_apertura":apertura,"hora_cierre":cierre}, status=201)

# Operaciones de detalle para el panel administrativo Android.
class AdminUsuarioDetalleView(APIView):
    permission_classes = [IsAdminUser]
    def patch(self, request, pk):
        try: user = User.objects.get(pk=pk)
        except User.DoesNotExist: return Response({"detail":"Usuario no encontrado"}, status=404)
        username = request.data.get("username", user.username)
        email = request.data.get("email", user.email)
        role = request.data.get("role")
        if role and role not in ["administrador", "gerente", "deposito", "cajero"]:
            return Response({"detail":"Rol inválido"}, status=400)
        user.username = str(username).strip(); user.email = str(email).strip()
        if not user.username or not user.email: return Response({"detail":"Nombre y correo son obligatorios"}, status=400)
        if role == "administrador": user.is_staff = True
        elif role: user.is_staff = False
        user.save()
        if role:
            PerfilSistema.objects.update_or_create(usuario=user, defaults={"rol":role})
            role_names = {"administrador":"admin", "gerente":"gerencial", "deposito":"recepcion", "cajero":"caja"}
            with connection.cursor() as cursor:
                cursor.execute("SELECT id FROM roles WHERE nombre=%s AND activo=1 LIMIT 1", [role_names[role]])
                role_row=cursor.fetchone()
                cursor.execute("SELECT id FROM usuarios WHERE usuario=%s OR usuario=%s LIMIT 1", [user.username, request.data.get("username", user.username)])
                legacy=cursor.fetchone()
                if role_row and legacy:
                    cursor.execute("UPDATE usuarios SET nombre=%s,usuario=%s,rol_id=%s WHERE id=%s", [user.username,user.username,role_row[0],legacy[0]])
        return Response({"id":user.id,"username":user.username,"email":user.email,"role":role or getattr(getattr(user,"perfil_sistema",None),"rol","cajero")})
    def delete(self, request, pk):
        try: user = User.objects.get(pk=pk)
        except User.DoesNotExist: return Response({"detail":"Usuario no encontrado"}, status=404)
        if user.pk == request.user.pk: return Response({"detail":"No podés eliminar tu propio usuario"}, status=400)
        user.delete(); return Response(status=204)

class AdminSucursalDetalleView(APIView):
    permission_classes = [IsAdminUser]
    def patch(self, request, pk):
        nombre=str(request.data.get("nombre", "")).strip(); domicilio=str(request.data.get("domicilio", "")).strip(); razon=str(request.data.get("razon_social", "")).strip()
        if not nombre or not domicilio or not razon: return Response({"detail":"Todos los campos son obligatorios"},status=400)
        with connection.cursor() as cursor:
            cursor.execute("UPDATE sucursales SET nombre=%s,direccion=%s,rs=%s WHERE id=%s",[nombre,domicilio,razon,pk])
            if cursor.rowcount == 0:
                cursor.execute("SELECT id FROM sucursales WHERE id=%s",[pk])
                if not cursor.fetchone(): return Response({"detail":"Sucursal no encontrada"},status=404)
        return Response({"id":int(pk),"nombre":nombre,"domicilio":domicilio,"razon_social":razon})
    def delete(self, request, pk):
        with connection.cursor() as cursor:
            cursor.execute("SELECT id FROM cajas WHERE sucursal_id=%s LIMIT 1",[pk])
            if cursor.fetchone(): return Response({"detail":"No se puede eliminar una sucursal que tiene cajas asociadas"},status=400)
            cursor.execute("DELETE FROM sucursales WHERE id=%s",[pk])
            if cursor.rowcount == 0: return Response({"detail":"Sucursal no encontrada"},status=404)
        return Response(status=204)

class AdminCajaDetalleView(APIView):
    permission_classes = [IsAdminUser]
    def patch(self, request, pk):
        try: sucursal=int(request.data.get("sucursal")); nombre=str(request.data.get("nombre", "")).strip()
        except (TypeError,ValueError): return Response({"detail":"Sucursal inválida"},status=400)
        cajero=request.data.get("cajero")
        with connection.cursor() as cursor:
            cursor.execute("SELECT id FROM sucursales WHERE id=%s",[sucursal])
            if not cursor.fetchone(): return Response({"detail":"La sucursal no existe"},status=400)
            legacy_cashier=None
            if cajero not in (None,"",0,"0"):
                try: u=User.objects.get(pk=int(cajero))
                except (ValueError,User.DoesNotExist): return Response({"detail":"Cajero inválido"},status=400)
                cursor.execute("SELECT id FROM usuarios WHERE usuario=%s AND estado=1 LIMIT 1",[u.username]); found=cursor.fetchone()
                if not found: return Response({"detail":"El usuario no está sincronizado con la tabla operativa usuarios"},status=400)
                legacy_cashier=found[0]
            cursor.execute("UPDATE cajas SET sucursal_id=%s,nombre=%s,usuario_id=%s WHERE id=%s",[sucursal,nombre,legacy_cashier,pk])
            if cursor.rowcount == 0:
                cursor.execute("SELECT id FROM cajas WHERE id=%s",[pk])
                if not cursor.fetchone(): return Response({"detail":"Caja no encontrada"},status=404)
            apertura=str(request.data.get("hora_apertura","09:00")); cierre=str(request.data.get("hora_cierre","18:00"))
            if parse_time(apertura) is None or parse_time(cierre) is None: return Response({"detail":"Las horas deben tener formato HH:mm"},status=400)
            cursor.execute("CREATE TABLE IF NOT EXISTS caja_horarios (caja_id INT NOT NULL PRIMARY KEY, hora_apertura TIME NOT NULL DEFAULT '09:00:00', hora_cierre TIME NOT NULL DEFAULT '18:00:00') ENGINE=InnoDB DEFAULT CHARSET=utf8mb4")
            cursor.execute("INSERT INTO caja_horarios(caja_id,hora_apertura,hora_cierre) VALUES(%s,%s,%s) ON DUPLICATE KEY UPDATE hora_apertura=VALUES(hora_apertura),hora_cierre=VALUES(hora_cierre)",[pk,apertura,cierre])
        return Response({"id":int(pk),"sucursal":sucursal,"nombre":nombre,"cajero":legacy_cashier,"hora_apertura":apertura,"hora_cierre":cierre})
    def delete(self, request, pk):
        with transaction.atomic():
            with connection.cursor() as cursor:

                # Verificar que la caja exista y bloquearla
                cursor.execute(
                    "SELECT id FROM cajas WHERE id=%s FOR UPDATE",
                    [pk]
                )
                caja = cursor.fetchone()

                if not caja:
                    return Response(
                        {"detail": "Caja no encontrada"},
                        status=status.HTTP_404_NOT_FOUND
                    )
                cursor.execute(
                    "UPDATE usuarios SET caja_id = NULL WHERE caja_id = %s",
                    [pk]
                )
                # Eliminar los movimientos asociados
                cursor.execute(
                    "DELETE FROM caja_movimientos WHERE caja_id=%s",
                    [pk]
                )
                movimientos_eliminados = cursor.rowcount

                # Eliminar los horarios asociados
                cursor.execute(
                    "DELETE FROM caja_horarios WHERE caja_id=%s",
                    [pk]
                )

                # Eliminar finalmente la caja
                cursor.execute(
                    "DELETE FROM cajas WHERE id=%s",
                    [pk]
                )

        return Response(
            {
                "detail": "Caja eliminada correctamente",
                "movimientos_eliminados": movimientos_eliminados
            },
            status=status.HTTP_200_OK
        )

# ========================= MODULO GERENTE =========================
from datetime import datetime, date as datetime_date, time as datetime_time, timedelta
from zoneinfo import ZoneInfo

ARGENTINA_TZ = ZoneInfo("America/Argentina/Buenos_Aires")
UTC_TZ = ZoneInfo("UTC")

def _argentina_day_bounds(day):
    start = datetime.combine(day, datetime_time.min, tzinfo=ARGENTINA_TZ)
    end = start + timedelta(days=1)
    return (start.astimezone(UTC_TZ).replace(tzinfo=None), end.astimezone(UTC_TZ).replace(tzinfo=None))
from django.utils.dateparse import parse_date


def _sales_period_bounds(query_params):
    """Devuelve un WHERE y sus parámetros para filtrar ventas por día/mes/año.

    Las fechas se interpretan en hora Argentina y se convierten al UTC naive
    en el que se guardan las facturas.
    """
    periodo = (query_params.get("periodo") or query_params.get("period") or "").strip().lower()
    if not periodo:
        return "", []

    def to_stored(start, end):
        return (start.astimezone(UTC_TZ).replace(tzinfo=None),
                end.astimezone(UTC_TZ).replace(tzinfo=None))

    if periodo == "dia":
        raw = query_params.get("fecha") or query_params.get("date") or ""
        day = parse_date(raw)
        if not day:
            raise ValueError("La fecha debe tener formato YYYY-MM-DD")
        start, end = _argentina_day_bounds(day)
    elif periodo == "mes":
        raw = query_params.get("mes") or query_params.get("month") or ""
        day = parse_date(f"{raw}-01")
        if not day:
            raise ValueError("El mes debe tener formato YYYY-MM")
        next_month = datetime_date(day.year + (day.month == 12), (day.month % 12) + 1, 1)
        start, end = to_stored(
            datetime.combine(day, datetime_time.min, tzinfo=ARGENTINA_TZ),
            datetime.combine(next_month, datetime_time.min, tzinfo=ARGENTINA_TZ),
        )
    elif periodo in ("anio", "ano", "año"):
        raw = query_params.get("anio") or query_params.get("year") or ""
        day = parse_date(f"{raw}-01-01")
        if not day:
            raise ValueError("El año debe tener formato YYYY")
        next_year = datetime_date(day.year + 1, 1, 1)
        start, end = to_stored(
            datetime.combine(day, datetime_time.min, tzinfo=ARGENTINA_TZ),
            datetime.combine(next_year, datetime_time.min, tzinfo=ARGENTINA_TZ),
        )
    else:
        raise ValueError("Periodo invalido. Use dia, mes o anio")

    return " AND fecha >= %s AND fecha < %s", [start, end]


def _sales_id_filter(query_params):
    """Filtra una factura por su ID."""
    raw_id = (
        query_params.get("id")
        or query_params.get("factura_id")
        or query_params.get("search")
        or ""
    ).strip()

    if not raw_id:
        return "", []

    try:
        invoice_id = int(raw_id)
    except (TypeError, ValueError):
        raise ValueError("El ID de la factura debe ser un número entero")

    if invoice_id < 1:
        raise ValueError("El ID de la factura debe ser mayor que cero")

    return " AND id = %s", [invoice_id]


def _is_manager(user):
    perfil = getattr(user, "perfil_sistema", None)
    return bool(user.is_staff or user.is_superuser or (perfil and perfil.rol == "gerente"))


def _manager_required(request):
    if not request.user.is_authenticated:
        return Response({"detail": "Autenticación requerida"}, status=401)
    if not _is_manager(request.user):
        return Response({"detail": "No tenés permisos para acceder al módulo Gerente"}, status=403)
    return None


def _ensure_manager_tables(cursor):
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS caja_horarios (
            caja_id INT NOT NULL PRIMARY KEY,
            hora_apertura TIME NOT NULL DEFAULT '09:00:00',
            hora_cierre TIME NOT NULL DEFAULT '18:00:00'
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """)
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS gerente_configuracion (
            sucursal_id INT NOT NULL PRIMARY KEY,
            hora_limite_ventas TIME NOT NULL DEFAULT '18:00:00'
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """)


class GerenteConfiguracionView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        denied = _manager_required(request)
        if denied: return denied
        with connection.cursor() as cursor:
            _ensure_manager_tables(cursor)
            cursor.execute("SELECT id, nombre FROM sucursales ORDER BY id")
            branches = cursor.fetchall()
            result = []
            for branch_id, branch_name in branches:
                cursor.execute("SELECT hora_limite_ventas FROM gerente_configuracion WHERE sucursal_id=%s", [branch_id])
                config = cursor.fetchone()
                cursor.execute("""
                    SELECT c.id, c.nombre, COALESCE(h.hora_apertura,'09:00:00'),
                           COALESCE(h.hora_cierre,'18:00:00')
                    FROM cajas c LEFT JOIN caja_horarios h ON h.caja_id=c.id
                    WHERE c.sucursal_id=%s ORDER BY c.id
                """, [branch_id])
                boxes = [{"id":r[0],"nombre":r[1] or "Caja","hora_apertura":str(r[2]),"hora_cierre":str(r[3])} for r in cursor.fetchall()]
                result.append({"sucursal_id":branch_id,"sucursal":branch_name or "Sucursal",
                               "hora_limite_ventas":str(config[0]) if config else "18:00:00","cajas":boxes})
        return Response(result)

    def patch(self, request):
        denied = _manager_required(request)
        if denied: return denied
        try: branch_id = int(request.data.get("sucursal_id"))
        except (TypeError, ValueError): return Response({"detail":"Sucursal inválida"}, status=400)
        limit = request.data.get("hora_limite_ventas")
        if limit is not None and parse_time(str(limit)) is None:
            return Response({"detail":"La hora límite debe tener formato HH:mm"}, status=400)
        with connection.cursor() as cursor:
            _ensure_manager_tables(cursor)
            cursor.execute("SELECT id FROM sucursales WHERE id=%s", [branch_id])
            if not cursor.fetchone(): return Response({"detail":"Sucursal no encontrada"}, status=404)
            if limit is not None:
                cursor.execute("INSERT INTO gerente_configuracion(sucursal_id,hora_limite_ventas) VALUES(%s,%s) ON DUPLICATE KEY UPDATE hora_limite_ventas=VALUES(hora_limite_ventas)", [branch_id, str(limit)])
            box_id = request.data.get("caja_id")
            if box_id is not None:
                try: box_id = int(box_id)
                except (TypeError, ValueError): return Response({"detail":"Caja inválida"}, status=400)
                opening = str(request.data.get("hora_apertura", ""))
                closing = str(request.data.get("hora_cierre", ""))
                if parse_time(opening) is None or parse_time(closing) is None:
                    return Response({"detail":"Las horas de apertura y cierre deben tener formato HH:mm"}, status=400)
                if opening >= closing:
                    return Response({"detail":"La apertura debe ser anterior al cierre"}, status=400)
                cursor.execute("SELECT id FROM cajas WHERE id=%s AND sucursal_id=%s", [box_id, branch_id])
                if not cursor.fetchone(): return Response({"detail":"La caja no pertenece a la sucursal"}, status=404)
                cursor.execute("INSERT INTO caja_horarios(caja_id,hora_apertura,hora_cierre) VALUES(%s,%s,%s) ON DUPLICATE KEY UPDATE hora_apertura=VALUES(hora_apertura),hora_cierre=VALUES(hora_cierre)", [box_id, opening, closing])
        return Response({"detail":"Configuración guardada"})


class GerenteReportesView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        denied = _manager_required(request)
        if denied: return denied
        tipo = (request.query_params.get("tipo") or "").strip().lower()
        fecha_text = request.query_params.get("fecha")
        desde_text = request.query_params.get("desde")
        hasta_text = request.query_params.get("hasta")
        fecha = parse_date(fecha_text) if fecha_text else None
        desde = parse_date(desde_text) if desde_text else None
        hasta = parse_date(hasta_text) if hasta_text else None
        if fecha_text and not fecha: return Response({"detail":"Fecha inválida (YYYY-MM-DD)"}, status=400)
        if desde_text and not desde: return Response({"detail":"Fecha desde inválida"}, status=400)
        if hasta_text and not hasta: return Response({"detail":"Fecha hasta inválida"}, status=400)
        if desde and hasta and desde > hasta: return Response({"detail":"El rango de fechas es inválido"}, status=400)
        date_filter = ""
        params = []
        if fecha:
            start_at, end_at = _argentina_day_bounds(fecha)
            date_filter = " AND f.fecha >= %s AND f.fecha < %s"
            params.extend([start_at, end_at])
        else:
            if desde:
                start_at, _ = _argentina_day_bounds(desde)
                date_filter += " AND f.fecha >= %s"; params.append(start_at)
            if hasta:
                _, end_at = _argentina_day_bounds(hasta)
                date_filter += " AND f.fecha < %s"; params.append(end_at)

        with connection.cursor() as cursor:
            if tipo == "cajas":
                cursor.execute("""
                    SELECT f.id, f.fecha, f.caja_id, COALESCE(c.nombre,'Caja'),
                           f.usuario_id, COALESCE(u.nombre,'Sin usuario'), f.total, f.tipo
                    FROM facturas f LEFT JOIN cajas c ON c.id=f.caja_id
                    LEFT JOIN usuarios u ON u.id=f.usuario_id
                    WHERE f.tipo='PV' AND f.cobrada=1 """ + date_filter + " ORDER BY f.fecha DESC, f.id DESC LIMIT 1000", params)
                rows = [{"venta_id":r[0],"fecha":r[1].isoformat(sep=" ") if r[1] else "","caja_id":r[2],"caja":r[3],"usuario_id":r[4],"usuario":r[5],"total":float(r[6] or 0),"tipo":r[7]} for r in cursor.fetchall()]
                return Response({"tipo":tipo,"resultados":rows,"cantidad":len(rows)})

            if tipo == "productos":
                cursor.execute("""
                    SELECT d.producto_id, COALESCE(p.descripcion,'Producto'), SUM(d.cantidad),
                           SUM(d.subtotal), SUM(d.cantidad * COALESCE(p.precio_costo,0))
                    FROM factura_detalle d INNER JOIN facturas f ON f.id=d.factura_id
                    LEFT JOIN productos p ON p.id=d.producto_id
                    WHERE f.tipo='PV' AND f.cobrada=1 """ + date_filter + " GROUP BY d.producto_id, p.descripcion ORDER BY SUM(d.cantidad) DESC LIMIT 1000", params)
                rows = [{"producto_id":r[0],"producto":r[1],"cantidad":int(r[2] or 0),"total_vendido":float(r[3] or 0),"costo_estimado":float(r[4] or 0)} for r in cursor.fetchall()]
                return Response({"tipo":tipo,"resultados":rows,"cantidad":len(rows)})

            if tipo in ("recaudacion", "ganancia"):
                if not fecha: return Response({"detail":"Este informe requiere el parámetro fecha=YYYY-MM-DD"}, status=400)
                start_at, end_at = _argentina_day_bounds(fecha)
                cursor.execute("""
                    SELECT COALESCE(SUM(f.total),0), COUNT(*),
                           COALESCE(SUM(COALESCE(f.total_sin_ajuste,f.total)),0)
                    FROM facturas f WHERE f.tipo='PV' AND f.cobrada=1 AND f.fecha >= %s AND f.fecha < %s
                """, [start_at, end_at])
                total, count, gross = cursor.fetchone()
                cursor.execute("""
                    SELECT COALESCE(SUM(d.subtotal - (d.cantidad * COALESCE(p.precio_costo,0))),0)
                    FROM factura_detalle d INNER JOIN facturas f ON f.id=d.factura_id
                    LEFT JOIN productos p ON p.id=d.producto_id
                    WHERE f.tipo='PV' AND f.cobrada=1 AND f.fecha >= %s AND f.fecha < %s
                """, [start_at, end_at])
                profit = float(cursor.fetchone()[0] or 0)
                return Response({"tipo":tipo,"fecha":fecha.isoformat(),"recaudacion":float(total or 0),"ventas":int(count or 0),"total_sin_ajuste":float(gross or 0),"ganancia_estimada":profit if tipo=="ganancia" else None})

        return Response({"detail":"Tipo de informe inválido. Usá cajas, productos, recaudacion o ganancia"}, status=400)


# ========================= CAJERO / PUNTO DE VENTA =========================
# Tablas propias del flujo POS. Se mantienen separadas del dump SQL legado
# para no asumir columnas que no están documentadas en ese esquema.
import secrets
import uuid

def _ensure_pos_tables(cursor):
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS pos_caja_sesiones (
            id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
            caja_id INT NOT NULL,
            usuario_id INT NOT NULL,
            estado VARCHAR(16) NOT NULL DEFAULT 'abierta',
            scanner_token VARCHAR(80) NOT NULL,
            abierta_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
            cerrada_en DATETIME NULL,
            INDEX idx_pos_caja_estado (caja_id, estado),
            UNIQUE KEY uq_pos_scanner_token (scanner_token)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """)
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS pos_scanner_eventos (
            id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
            sesion_id BIGINT NOT NULL,
            codigo_barra VARCHAR(128) NOT NULL,
            recibido_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
            consumido TINYINT(1) NOT NULL DEFAULT 0,
            INDEX idx_pos_scanner_pendiente (sesion_id, consumido, id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """)
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS pos_pagos (
            id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
            factura_id INT NOT NULL,
            medio VARCHAR(16) NOT NULL,
            monto DECIMAL(12,2) NOT NULL,
            fecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX idx_pos_pago_factura (factura_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """)
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS pos_vouchers (
            id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
            codigo VARCHAR(32) NOT NULL,
            factura_id INT NOT NULL,
            monto DECIMAL(12,2) NOT NULL,
            saldo DECIMAL(12,2) NOT NULL DEFAULT 0,
            estado VARCHAR(16) NOT NULL DEFAULT 'usado',
            creado_por INT NOT NULL,
            creado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
            UNIQUE KEY uq_pos_voucher_codigo (codigo)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """)

    cursor.execute("SHOW COLUMNS FROM pos_caja_sesiones LIKE 'efectivo_inicial'")
    if not cursor.fetchone():
        cursor.execute("ALTER TABLE pos_caja_sesiones ADD COLUMN efectivo_inicial DECIMAL(12,2) NOT NULL DEFAULT 0")
    cursor.execute("SHOW COLUMNS FROM pos_vouchers LIKE 'medio_pago'")
    if not cursor.fetchone():
        cursor.execute("ALTER TABLE pos_vouchers ADD COLUMN medio_pago VARCHAR(16) NOT NULL DEFAULT 'efectivo'")
    cursor.execute("ALTER TABLE pos_vouchers MODIFY factura_id INT NULL")


def _cajero_legacy_user(request, cursor):
    cursor.execute(
        "SELECT id FROM usuarios WHERE usuario=%s AND estado=1 LIMIT 1",
        [request.user.username]
    )
    return cursor.fetchone()


@api_view(["GET"])
@permission_classes([IsAuthenticated])
def CajeroCajas(request):
    with connection.cursor() as cursor:
        _ensure_pos_tables(cursor)
        legacy_user = _cajero_legacy_user(request, cursor)
        if not legacy_user:
            return Response({"detail":"Tu usuario no está vinculado a un operador de caja del sistema SQL."}, status=403)
        cursor.execute("""
            SELECT c.id, c.nombre, c.sucursal_id, COALESCE(s.nombre,'Sucursal'),
                   COALESCE(h.hora_apertura,'09:00:00'),
                   COALESCE(h.hora_cierre,'18:00:00'),
                   COALESCE(ps.estado,'cerrada'), ps.id
            FROM cajas c
            LEFT JOIN sucursales s ON s.id=c.sucursal_id
            LEFT JOIN caja_horarios h ON h.caja_id=c.id
            LEFT JOIN pos_caja_sesiones ps ON ps.caja_id=c.id
                AND ps.usuario_id=%s AND ps.estado='abierta'
            WHERE c.usuario_id=%s
            ORDER BY c.id
        """, [legacy_user[0], legacy_user[0]])
        rows = cursor.fetchall()
    return Response([{
        "id": int(r[0]), "nombre": r[1] or "Caja",
        "sucursal_id": int(r[2]), "sucursal": r[3],
        "hora_apertura": str(r[4]), "hora_cierre": str(r[5]),
        "estado": r[6], "sesion_id": int(r[7]) if r[7] else None
    } for r in rows])


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def CajeroAbrirCaja(request, caja_id):
    try:
        opening_amount = round(float(request.data.get("monto_inicial", 0) or 0), 2)
    except (TypeError, ValueError):
        return Response({"detail":"El monto inicial no es válido."}, status=400)
    if opening_amount < 0:
        return Response({"detail":"El monto inicial no puede ser negativo."}, status=400)
    with connection.cursor() as cursor:
        _ensure_pos_tables(cursor)
        legacy_user = _cajero_legacy_user(request, cursor)
        if not legacy_user:
            return Response({"detail":"Tu usuario no está vinculado a un operador de caja."}, status=403)
        cursor.execute("""
            SELECT c.id, c.sucursal_id, COALESCE(h.hora_apertura,'09:00:00'),
                   COALESCE(h.hora_cierre,'18:00:00')
            FROM cajas c LEFT JOIN caja_horarios h ON h.caja_id=c.id
            WHERE c.id=%s AND c.usuario_id=%s
        """, [caja_id, legacy_user[0]])
        box = cursor.fetchone()
        if not box:
            return Response({"detail":"La caja no está asignada a tu usuario."}, status=403)
        cursor.execute("SELECT id, scanner_token FROM pos_caja_sesiones WHERE caja_id=%s AND usuario_id=%s AND estado='abierta' ORDER BY id DESC LIMIT 1", [caja_id, legacy_user[0]])
        active = cursor.fetchone()
        if active:
            return Response({"detail":"La caja ya está abierta.", "sesion_id":int(active[0]), "scanner_token":active[1]}, status=409)
        cursor.execute("SELECT id FROM pos_caja_sesiones WHERE caja_id=%s AND estado='abierta' LIMIT 1", [caja_id])
        if cursor.fetchone():
            return Response({"detail":"La caja ya está abierta por otra sesión de cajero."}, status=409)
        current_clock = timezone.localtime(timezone.now(), ARGENTINA_TZ).time().strftime("%H:%M:%S")
        if not (str(box[2]) <= current_clock <= str(box[3])):
            return Response({"detail":f"La caja está fuera de su horario ({str(box[2])[:5]} a {str(box[3])[:5]})."}, status=403)
        token = secrets.token_urlsafe(24)
        cursor.execute("""
            INSERT INTO pos_caja_sesiones (caja_id, usuario_id, estado, scanner_token, efectivo_inicial)
            VALUES (%s,%s,'abierta',%s,%s)
        """, [caja_id, legacy_user[0], token, opening_amount])
        session_id = cursor.lastrowid
    return Response({"caja_id":int(caja_id), "sesion_id":int(session_id),
                     "scanner_token":token, "estado":"abierta", "monto_inicial":opening_amount}, status=201)


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def CajeroCerrarCaja(request, caja_id):
    with connection.cursor() as cursor:
        _ensure_pos_tables(cursor)
        legacy_user = _cajero_legacy_user(request, cursor)
        if not legacy_user:
            return Response({"detail":"Usuario cajero no vinculado."}, status=403)
        cursor.execute("""
            UPDATE pos_caja_sesiones SET estado='cerrada', cerrada_en=NOW()
            WHERE caja_id=%s AND usuario_id=%s AND estado='abierta'
        """, [caja_id, legacy_user[0]])
        if cursor.rowcount == 0:
            return Response({"detail":"No hay una sesión abierta para esta caja."}, status=409)
    return Response({"caja_id":int(caja_id), "estado":"cerrada"})


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def CajeroScannerEnviar(request, scanner_token):
    barcode = str(request.data.get("codigo_barra", request.data.get("barcode", ""))).strip()
    if not barcode or len(barcode) > 128:
        return Response({"detail":"Código de barras inválido."}, status=400)
    with connection.cursor() as cursor:
        _ensure_pos_tables(cursor)
        legacy_user = _cajero_legacy_user(request, cursor)
        if not legacy_user:
            return Response({"detail":"Usuario no vinculado."}, status=403)
        cursor.execute("""
            SELECT id FROM pos_caja_sesiones
            WHERE scanner_token=%s AND usuario_id=%s AND estado='abierta'
            LIMIT 1
        """, [scanner_token, legacy_user[0]])
        session = cursor.fetchone()
        if not session:
            return Response({"detail":"La sesión de escaneo no existe o está cerrada."}, status=404)
        cursor.execute("INSERT INTO pos_scanner_eventos (sesion_id,codigo_barra) VALUES (%s,%s)", [session[0], barcode])
    return Response({"recibido":True}, status=202)


@api_view(["GET"])
@permission_classes([IsAuthenticated])
def CajeroScannerSiguiente(request, caja_id):
    with connection.cursor() as cursor:
        _ensure_pos_tables(cursor)
        legacy_user = _cajero_legacy_user(request, cursor)
        if not legacy_user:
            return Response({"detail":"Usuario no vinculado."}, status=403)
        cursor.execute("""
            SELECT e.id, e.codigo_barra
            FROM pos_scanner_eventos e
            INNER JOIN pos_caja_sesiones s ON s.id=e.sesion_id
            WHERE s.caja_id=%s AND s.usuario_id=%s AND s.estado='abierta'
              AND e.consumido=0
            ORDER BY e.id LIMIT 1
        """, [caja_id, legacy_user[0]])
        event = cursor.fetchone()
        if not event:
            return Response({"pending":False})
        cursor.execute("UPDATE pos_scanner_eventos SET consumido=1 WHERE id=%s", [event[0]])
    return Response({"pending":True, "event_id":int(event[0]), "codigo_barra":event[1]})


def _crear_venta_cajero(request):
    items = request.data.get("items", [])
    if not isinstance(items, list) or not items:
        return Response({"detail":"La factura debe incluir productos."}, status=400)
    try:
        caja_id = int(request.data.get("caja_id"))
        session_id = int(request.data.get("sesion_id"))
    except (TypeError, ValueError):
        return Response({"detail":"Caja o sesión inválida."}, status=400)
    payment = request.data.get("pago", {})
    try:
        cash = round(float(payment.get("efectivo", 0) or 0), 2)
        card = round(float(payment.get("tarjeta", 0) or 0), 2)
        voucher = round(float(payment.get("voucher", 0) or 0), 2)
        transfer = round(float(payment.get("transferencia", 0) or 0), 2)
        voucher_code = str(payment.get("voucher_code", "")).strip().upper()
    except (TypeError, ValueError):
        return Response({"detail":"Importes de pago inválidos."}, status=400)
    if min(cash, card, voucher, transfer) < 0:
        return Response({"detail":"Los importes no pueden ser negativos."}, status=400)

    with connection.cursor() as setup_cursor:
        _ensure_pos_tables(setup_cursor)
        _ensure_manager_tables(setup_cursor)

    with transaction.atomic():
        with connection.cursor() as cursor:
            legacy_user = _cajero_legacy_user(request, cursor)
            if not legacy_user:
                return Response({"detail":"Tu usuario no está vinculado a un operador SQL."}, status=403)
            cursor.execute("""
                SELECT c.id,c.sucursal_id FROM cajas c
                WHERE c.id=%s AND c.usuario_id=%s
            """, [caja_id, legacy_user[0]])
            box = cursor.fetchone()
            if not box:
                return Response({"detail":"La caja no está asignada a tu usuario."}, status=403)
            cursor.execute("""
                SELECT id FROM pos_caja_sesiones
                WHERE id=%s AND caja_id=%s AND usuario_id=%s AND estado='abierta'
                FOR UPDATE
            """, [session_id, caja_id, legacy_user[0]])
            if not cursor.fetchone():
                return Response({"detail":"La caja no está abierta o la sesión venció."}, status=409)

            current_clock = timezone.localtime(timezone.now(), ARGENTINA_TZ).time().strftime("%H:%M:%S")
            cursor.execute("SELECT COALESCE(hora_apertura,'09:00:00'),COALESCE(hora_cierre,'18:00:00') FROM caja_horarios WHERE caja_id=%s", [caja_id])
            hours = cursor.fetchone() or ("09:00:00","18:00:00")
            if not (str(hours[0]) <= current_clock <= str(hours[1])):
                return Response({"detail":"La caja está fuera de su horario de atención."}, status=403)
            cursor.execute("SELECT hora_limite_ventas FROM gerente_configuracion WHERE sucursal_id=%s", [box[1]])
            limit = cursor.fetchone()
            if limit and current_clock > str(limit[0]):
                return Response({"detail":f"Se alcanzó la hora límite de ventas ({str(limit[0])[:5]})."}, status=403)

            normalized = []
            total = 0.0
            for item in items:
                try:
                    product_id = int(item.get("productId", item.get("producto_id")))
                    quantity = int(item.get("quantity", item.get("cantidad")))
                except (TypeError, ValueError):
                    return Response({"detail":"Producto o cantidad inválida."}, status=400)
                if quantity < 1:
                    return Response({"detail":"La cantidad debe ser mayor a cero."}, status=400)
                cursor.execute("""
                    SELECT id,descripcion,precio_final,stock
                    FROM productos WHERE id=%s AND activo=1 FOR UPDATE
                """, [product_id])
                product = cursor.fetchone()
                if not product:
                    return Response({"detail":f"Producto {product_id} no encontrado."}, status=400)
                if int(product[3] or 0) < quantity:
                    return Response({"detail":f"Stock insuficiente para {product[1]}."}, status=400)
                unit = float(product[2] or 0)
                subtotal = round(unit * quantity, 2)
                total = round(total + subtotal, 2)
                normalized.append((product, quantity, unit, subtotal))

            voucher_row = None
            if voucher_code:
                cursor.execute("SELECT id,monto,saldo,estado FROM pos_vouchers WHERE codigo=%s FOR UPDATE", [voucher_code])
                voucher_row = cursor.fetchone()
                if not voucher_row or voucher_row[3] != "activo":
                    return Response({"detail":"El voucher no existe o ya fue utilizado."}, status=400)
                # El voucher se consume una sola vez. Si su valor supera el total,
                # la diferencia se pierde; si es menor, se completa con otro medio.
                voucher_face_value = round(float(voucher_row[2] or voucher_row[1] or 0), 2)
                voucher = min(voucher_face_value, total)
            elif voucher > 0:
                return Response({"detail":"Para utilizar un voucher debés ingresar su código."}, status=400)
            if round(cash + card + transfer + voucher, 2) != round(total, 2):
                return Response({"detail":f"Los pagos deben sumar exactamente ${total:.2f}. El voucher aplicado es ${voucher:.2f}."}, status=400)

            cursor.execute("""
                INSERT INTO facturas (tipo,fecha,usuario_id,sucursal_id,caja_id,total,total_sin_ajuste,cobrada,cliente_nombre)
                VALUES ('PV',%s,%s,%s,%s,%s,%s,1,NULL)
            """, [timezone.now().replace(tzinfo=None), legacy_user[0], box[1], caja_id, total, total])
            invoice_id = cursor.lastrowid
            for product, quantity, unit, subtotal in normalized:
                cursor.execute("""
                    INSERT INTO factura_detalle (factura_id,producto_id,cantidad,precio_unitario,subtotal)
                    VALUES (%s,%s,%s,%s,%s)
                """, [invoice_id, product[0], quantity, unit, subtotal])
                cursor.execute("UPDATE productos SET stock=stock-%s WHERE id=%s", [quantity, product[0]])

            cursor.execute("INSERT INTO ventas (factura_id,monto_pagado,vuelto) VALUES (%s,%s,0)", [invoice_id, total])
            for method, amount in (("efectivo", cash), ("tarjeta", card), ("transferencia", transfer)):
                if amount > 0:
                    cursor.execute("INSERT INTO pos_pagos (factura_id,medio,monto) VALUES (%s,%s,%s)", [invoice_id, method, amount])

            if voucher > 0 and voucher_row:
                cursor.execute("UPDATE pos_vouchers SET factura_id=%s, saldo=0, estado='consumido' WHERE id=%s", [invoice_id, voucher_row[0]])
                cursor.execute("INSERT INTO pos_pagos (factura_id,medio,monto) VALUES (%s,'voucher',%s)", [invoice_id, voucher])

            return Response({
                "id":int(invoice_id), "date":timezone.now().isoformat(),
                "total":total, "userId":request.user.username,
                "clientName":"", "voucher_code":voucher_code,
                "items":[{"producto_id":int(p[0]),"nombre":p[1],"cantidad":q,
                          "precio_unitario":u,"subtotal":sub} for p,q,u,sub in normalized],
                "pago":{"efectivo":cash,"tarjeta":card,"transferencia":transfer,"voucher":voucher,"voucher_code":voucher_code}
            }, status=201)

# Operaciones ampliadas del módulo de caja.
from .pos_extra import crear_voucher, crear_achique, cerrar_caja_con_arqueo, informes_cierre_caja
