from django.db import migrations

FORWARD = [
    """CREATE TABLE IF NOT EXISTS pos_caja_sesiones (
        id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        caja_id INT NOT NULL,
        usuario_id INT NOT NULL,
        estado VARCHAR(16) NOT NULL DEFAULT 'abierta',
        scanner_token VARCHAR(80) NOT NULL,
        abierta_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        cerrada_en DATETIME NULL,
        INDEX idx_pos_caja_estado (caja_id, estado),
        UNIQUE KEY uq_pos_scanner_token (scanner_token)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS pos_scanner_eventos (
        id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        sesion_id BIGINT NOT NULL,
        codigo_barra VARCHAR(128) NOT NULL,
        recibido_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        consumido TINYINT(1) NOT NULL DEFAULT 0,
        INDEX idx_pos_scanner_pendiente (sesion_id, consumido, id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS pos_pagos (
        id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        factura_id INT NOT NULL,
        medio VARCHAR(16) NOT NULL,
        monto DECIMAL(12,2) NOT NULL,
        fecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        INDEX idx_pos_pago_factura (factura_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS pos_vouchers (
        id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        codigo VARCHAR(32) NOT NULL,
        factura_id INT NOT NULL,
        monto DECIMAL(12,2) NOT NULL,
        saldo DECIMAL(12,2) NOT NULL DEFAULT 0,
        estado VARCHAR(16) NOT NULL DEFAULT 'usado',
        creado_por INT NOT NULL,
        creado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        UNIQUE KEY uq_pos_voucher_codigo (codigo)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
]

class Migration(migrations.Migration):
    dependencies = [("Api", "0006_gerente_configuracion")]
    operations = [migrations.RunSQL(sql=FORWARD, reverse_sql=migrations.RunSQL.noop)]
