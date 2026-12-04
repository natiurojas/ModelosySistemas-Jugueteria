"""Operaciones adicionales del punto de venta. Tablas MySQL del sistema legado."""
import secrets
from decimal import Decimal, InvalidOperation

from django.db import connection, transaction
from django.utils import timezone
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

CENT = Decimal("0.01")


def _money(value, default=None):
    try:
        return Decimal(str(value)).quantize(CENT)
    except (InvalidOperation, TypeError, ValueError):
        return default


def _legacy_user(request, cursor):
    cursor.execute(
        "SELECT id FROM usuarios WHERE usuario=%s AND estado=1 LIMIT 1",
        [request.user.username],
    )
    row = cursor.fetchone()
    return int(row[0]) if row else None


def _tables(cursor):
    cursor.execute("""CREATE TABLE IF NOT EXISTS pos_vouchers (
      id BIGINT AUTO_INCREMENT PRIMARY KEY,
      codigo VARCHAR(32) NOT NULL UNIQUE,
      factura_id INT NULL,
      monto DECIMAL(12,2) NOT NULL,
      saldo DECIMAL(12,2) NOT NULL DEFAULT 0,
      estado VARCHAR(16) NOT NULL DEFAULT 'activo',
      creado_por INT NOT NULL,
      creado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
      medio_pago VARCHAR(16) NOT NULL DEFAULT 'efectivo',
      consumido_en DATETIME NULL,
      INDEX idx_pos_voucher_estado(estado)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""")
    cursor.execute("""CREATE TABLE IF NOT EXISTS pos_achiques (
      id BIGINT AUTO_INCREMENT PRIMARY KEY,
      sesion_id BIGINT NOT NULL,
      caja_id INT NOT NULL,
      usuario_id INT NOT NULL,
      monto DECIMAL(12,2) NOT NULL,
      motivo VARCHAR(255) NOT NULL,
      fecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
      INDEX idx_pos_achique_sesion(sesion_id), INDEX idx_pos_achique_caja(caja_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""")
    cursor.execute("""CREATE TABLE IF NOT EXISTS pos_cierres (
      id BIGINT AUTO_INCREMENT PRIMARY KEY,
      sesion_id BIGINT NOT NULL UNIQUE,
      caja_id INT NOT NULL,
      usuario_id INT NOT NULL,
      fecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
      efectivo_inicial DECIMAL(12,2) NOT NULL,
      ventas_efectivo DECIMAL(12,2) NOT NULL,
      ventas_digital DECIMAL(12,2) NOT NULL,
      ventas_voucher DECIMAL(12,2) NOT NULL,
      achiques DECIMAL(12,2) NOT NULL,
      efectivo_esperado DECIMAL(12,2) NOT NULL,
      efectivo_declarado DECIMAL(12,2) NOT NULL,
      diferencia DECIMAL(12,2) NOT NULL,
      INDEX idx_pos_cierre_caja(caja_id), INDEX idx_pos_cierre_fecha(fecha)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""")
    cursor.execute("""CREATE TABLE IF NOT EXISTS pos_notas_credito (
      id BIGINT AUTO_INCREMENT PRIMARY KEY,
      factura_id INT NOT NULL,
      caja_id INT NOT NULL,
      sesion_id BIGINT NOT NULL,
      usuario_id INT NOT NULL,
      motivo VARCHAR(255) NOT NULL,
      monto DECIMAL(12,2) NOT NULL,
      fecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
      UNIQUE KEY uq_pos_nota_factura(factura_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""")
    # Compatibilidad con la tabla pos_vouchers creada en migraciones anteriores.
    for column, ddl in (
        ("medio_pago", "ADD COLUMN medio_pago VARCHAR(16) NOT NULL DEFAULT 'efectivo'"),
        ("consumido_en", "ADD COLUMN consumido_en DATETIME NULL"),
    ):
        cursor.execute("SHOW COLUMNS FROM pos_vouchers LIKE %s", [column])
        if not cursor.fetchone():
            cursor.execute("ALTER TABLE pos_vouchers " + ddl)
    cursor.execute("ALTER TABLE pos_vouchers MODIFY factura_id INT NULL")
    cursor.execute("SHOW COLUMNS FROM pos_caja_sesiones LIKE 'efectivo_inicial'")
    if not cursor.fetchone():
        cursor.execute("ALTER TABLE pos_caja_sesiones ADD COLUMN efectivo_inicial DECIMAL(12,2) NOT NULL DEFAULT 0")


def _assigned_open_session(cursor, caja_id, session_id, user_id):
    cursor.execute(
        "SELECT id, efectivo_inicial, abierta_en FROM pos_caja_sesiones "
        "WHERE id=%s AND caja_id=%s AND usuario_id=%s AND estado='abierta' FOR UPDATE",
        [session_id, caja_id, user_id],
    )
    return cursor.fetchone()


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def crear_voucher(request):
    amount = _money(request.data.get("monto"))
    method = str(request.data.get("medio_pago", "")).strip().lower()
    if amount is None or amount <= 0 or method not in ("efectivo", "tarjeta", "transferencia"):
        return Response({"detail": "Indicá un monto positivo y un medio válido (efectivo, tarjeta o transferencia)."}, status=400)
    with connection.cursor() as setup_cur:
        _tables(setup_cur)
    with transaction.atomic(), connection.cursor() as cur:
        uid = _legacy_user(request, cur)
        if not uid:
            return Response({"detail": "Usuario no vinculado al sistema operativo."}, status=403)
        code = secrets.token_hex(6).upper()
        cur.execute(
            "INSERT INTO pos_vouchers(codigo,factura_id,monto,saldo,estado,creado_por,medio_pago) "
            "VALUES(%s,NULL,%s,%s,'activo',%s,%s)",
            [code, amount, amount, uid, method],
        )
        voucher_id = cur.lastrowid
    return Response({"id": int(voucher_id), "codigo": code, "monto": float(amount), "medio_pago": method, "estado": "activo"}, status=201)


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def validar_voucher(request):
    code = str(request.data.get("codigo", "")).strip().upper()
    if not code:
        return Response({"detail": "Ingresá el código del voucher."}, status=400)
    with connection.cursor() as cur:
        _tables(cur)
        uid = _legacy_user(request, cur)
        if not uid:
            return Response({"detail": "Usuario no vinculado."}, status=403)
        cur.execute("SELECT id,monto,saldo,estado FROM pos_vouchers WHERE codigo=%s", [code])
        row = cur.fetchone()
    if not row or row[3] != "activo":
        return Response({"detail": "El voucher no existe o ya fue utilizado."}, status=404)
    return Response({"id": int(row[0]), "codigo": code, "monto": float(row[1]), "saldo": float(row[2]), "estado": row[3]})


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def crear_achique(request, caja_id):
    amount = _money(request.data.get("monto"))
    reason = str(request.data.get("motivo", "")).strip()
    try:
        session_id = int(request.data.get("sesion_id"))
    except (TypeError, ValueError):
        return Response({"detail": "Sesión inválida."}, status=400)
    if amount is None or amount <= 0 or not reason or len(reason) > 255:
        return Response({"detail": "El monto debe ser positivo y el motivo obligatorio (máximo 255 caracteres)."}, status=400)
    with connection.cursor() as setup_cur:
        _tables(setup_cur)
    with transaction.atomic(), connection.cursor() as cur:
        uid = _legacy_user(request, cur)
        if not uid:
            return Response({"detail": "Usuario no vinculado."}, status=403)
        cur.execute("SELECT id FROM cajas WHERE id=%s AND usuario_id=%s", [caja_id, uid])
        if not cur.fetchone():
            return Response({"detail": "La caja no está asignada a tu usuario."}, status=403)
        if not _assigned_open_session(cur, caja_id, session_id, uid):
            return Response({"detail": "No hay una sesión abierta válida."}, status=409)
        cur.execute(
            "INSERT INTO pos_achiques(sesion_id,caja_id,usuario_id,monto,motivo) VALUES(%s,%s,%s,%s,%s)",
            [session_id, caja_id, uid, amount, reason],
        )
        achique_id = cur.lastrowid
    return Response({"id": int(achique_id), "monto": float(amount), "motivo": reason, "registrado": True}, status=201)


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def cerrar_caja_con_arqueo(request, caja_id):
    try:
        session_id = int(request.data.get("sesion_id"))
    except (TypeError, ValueError):
        return Response({"detail": "Sesión inválida."}, status=400)
    declared = _money(request.data.get("efectivo_declarado"))
    if declared is None or declared < 0:
        return Response({"detail": "El efectivo declarado debe ser un importe válido y no negativo."}, status=400)

    with connection.cursor() as setup_cur:
        _tables(setup_cur)
    with transaction.atomic(), connection.cursor() as cur:
        uid = _legacy_user(request, cur)
        if not uid:
            return Response({"detail": "Usuario no vinculado."}, status=403)
        cur.execute("SELECT id FROM cajas WHERE id=%s AND usuario_id=%s", [caja_id, uid])
        if not cur.fetchone():
            return Response({"detail": "La caja no está asignada a tu usuario."}, status=403)
        session = _assigned_open_session(cur, caja_id, session_id, uid)
        if not session:
            return Response({"detail": "No hay una sesión abierta válida."}, status=409)
        opening = Decimal(str(session[1] or 0)).quantize(CENT)
        opened_at = session[2]
        cur.execute("""
            SELECT
              COALESCE(SUM(CASE WHEN p.medio='efectivo' THEN p.monto ELSE 0 END),0),
              COALESCE(SUM(CASE WHEN p.medio IN ('tarjeta','transferencia') THEN p.monto ELSE 0 END),0),
              COALESCE(SUM(CASE WHEN p.medio='voucher' THEN p.monto ELSE 0 END),0)
            FROM pos_pagos p
            INNER JOIN facturas f ON f.id=p.factura_id
            WHERE f.caja_id=%s AND f.fecha >= %s AND f.cobrada=1
        """, [caja_id, opened_at])
        cash, digital, vouchers = [Decimal(str(v or 0)).quantize(CENT) for v in cur.fetchone()]
        cur.execute("SELECT COALESCE(SUM(monto),0) FROM pos_achiques WHERE sesion_id=%s", [session_id])
        reductions = Decimal(str(cur.fetchone()[0] or 0)).quantize(CENT)
        expected = (opening + cash - reductions).quantize(CENT)
        difference = (declared - expected).quantize(CENT)
        if abs(difference) > Decimal("3000.00"):
            return Response({
                "detail": "La diferencia supera el máximo permitido de $3000. No se puede cerrar la caja.",
                "efectivo_esperado": float(expected), "efectivo_declarado": float(declared),
                "diferencia": float(difference),
            }, status=400)
        cur.execute("""
            INSERT INTO pos_cierres(sesion_id,caja_id,usuario_id,efectivo_inicial,ventas_efectivo,
              ventas_digital,ventas_voucher,achiques,efectivo_esperado,efectivo_declarado,diferencia)
            VALUES(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
        """, [session_id, caja_id, uid, opening, cash, digital, vouchers, reductions, expected, declared, difference])
        close_id = cur.lastrowid
        cur.execute("UPDATE pos_caja_sesiones SET estado='cerrada',cerrada_en=NOW() WHERE id=%s", [session_id])

    return Response({
        "id": int(close_id), "caja_id": int(caja_id), "sesion_id": session_id,
        "fecha": timezone.localtime(timezone.now()).isoformat(),
        "efectivo_inicial": float(opening), "ventas_efectivo": float(cash),
        "ventas_digital": float(digital), "ventas_voucher": float(vouchers),
        "achiques": float(reductions), "efectivo_esperado": float(expected),
        "efectivo_declarado": float(declared), "diferencia": float(difference),
    }, status=201)


@api_view(["GET"])
@permission_classes([IsAuthenticated])
def informes_cierre_caja(request, caja_id):
    with connection.cursor() as cur:
        _tables(cur)
        uid = _legacy_user(request, cur)
        if not uid:
            return Response({"detail": "Usuario no vinculado."}, status=403)
        cur.execute("SELECT id FROM cajas WHERE id=%s AND usuario_id=%s", [caja_id, uid])
        if not cur.fetchone():
            return Response({"detail": "La caja no está asignada a tu usuario."}, status=403)
        cur.execute("""
            SELECT id,sesion_id,fecha,efectivo_inicial,ventas_efectivo,ventas_digital,
              ventas_voucher,achiques,efectivo_esperado,efectivo_declarado,diferencia
            FROM pos_cierres WHERE caja_id=%s ORDER BY fecha DESC,id DESC
        """, [caja_id])
        rows = cur.fetchall()
    return Response([{
        "id": int(r[0]), "sesion_id": int(r[1]), "caja_id": int(caja_id),
        "numero_caja": int(caja_id), "fecha": r[2].isoformat(sep=" "),
        "efectivo_inicial": float(r[3]), "ventas_efectivo": float(r[4]),
        "ventas_digital": float(r[5]), "ventas_voucher": float(r[6]),
        "achiques": float(r[7]), "efectivo_esperado": float(r[8]),
        "efectivo_declarado": float(r[9]), "diferencia": float(r[10]),
    } for r in rows])


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def emitir_nota_credito(request, caja_id, factura_id):
    try:
        session_id = int(request.data.get("sesion_id"))
    except (TypeError, ValueError):
        return Response({"detail": "Sesión inválida."}, status=400)
    reason = str(request.data.get("motivo", "")).strip()
    if not reason or len(reason) > 255:
        return Response({"detail": "El motivo es obligatorio (máximo 255 caracteres)."}, status=400)
    with connection.cursor() as setup_cur:
        _tables(setup_cur)
    with transaction.atomic(), connection.cursor() as cur:
        uid = _legacy_user(request, cur)
        if not uid:
            return Response({"detail": "Usuario no vinculado."}, status=403)
        if not _assigned_open_session(cur, caja_id, session_id, uid):
            return Response({"detail": "La sesión de caja no está abierta."}, status=409)
        cur.execute("SELECT id,total FROM facturas WHERE id=%s AND caja_id=%s AND tipo='PV' AND cobrada=1 FOR UPDATE", [factura_id, caja_id])
        invoice = cur.fetchone()
        if not invoice:
            return Response({"detail": "No se encontró una venta cobrada de esta caja."}, status=404)
        cur.execute("SELECT id FROM pos_notas_credito WHERE factura_id=%s", [factura_id])
        if cur.fetchone():
            return Response({"detail": "Esta venta ya tiene una nota de crédito."}, status=409)
        cur.execute(
            "INSERT INTO pos_notas_credito(factura_id,caja_id,sesion_id,usuario_id,motivo,monto) VALUES(%s,%s,%s,%s,%s,%s)",
            [factura_id, caja_id, session_id, uid, reason, invoice[1]],
        )
        note_id = cur.lastrowid
    return Response({"id": int(note_id), "factura_id": int(factura_id), "monto": float(invoice[1]), "motivo": reason, "estado": "emitida"}, status=201)


@api_view(["GET"])
@permission_classes([IsAuthenticated])
def listar_achiques_caja(request, caja_id):
    """Lista los retiros/achiques asociados a una caja para el panel de administración."""
    role = getattr(getattr(request.user, "perfil_sistema", None), "rol", "")
    if not (request.user.is_staff or request.user.is_superuser or role in ("administrador", "gerente")):
        return Response({"detail": "No tenés permisos para consultar los achiques."}, status=403)
    with connection.cursor() as cur:
        cur.execute("""CREATE TABLE IF NOT EXISTS pos_achiques (
            id BIGINT AUTO_INCREMENT PRIMARY KEY,
            sesion_id BIGINT NOT NULL,
            caja_id INT NOT NULL,
            usuario_id INT NOT NULL,
            monto DECIMAL(12,2) NOT NULL,
            motivo VARCHAR(255) NOT NULL,
            fecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX idx_pos_achique_sesion(sesion_id),
            INDEX idx_pos_achique_caja(caja_id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""")
        cur.execute("SELECT id FROM cajas WHERE id=%s", [caja_id])
        if not cur.fetchone():
            return Response({"detail": "Caja no encontrada."}, status=404)
        cur.execute("""
            SELECT a.id, a.sesion_id, a.usuario_id, COALESCE(u.nombre, u.usuario, 'Usuario'),
                   a.monto, a.motivo, a.fecha
            FROM pos_achiques a
            LEFT JOIN usuarios u ON u.id=a.usuario_id
            WHERE a.caja_id=%s
            ORDER BY a.fecha DESC, a.id DESC
            LIMIT 500
        """, [caja_id])
        rows = cur.fetchall()
    return Response([
        {
            "id": int(row[0]), "sesion_id": int(row[1]), "usuario_id": int(row[2]),
            "usuario": row[3] or "Usuario", "monto": float(row[4] or 0),
            "motivo": row[5] or "",
            "fecha": row[6].isoformat(sep=" ") if row[6] else ""
        }
        for row in rows
    ])
