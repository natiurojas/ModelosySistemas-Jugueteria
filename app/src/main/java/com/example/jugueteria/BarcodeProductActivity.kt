
package com.example.jugueteria

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.ImageButton
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import com.google.mlkit.vision.barcode.BarcodeScanner
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import org.json.JSONObject
import retrofit2.Call
import retrofit2.Callback
import retrofit2.Response
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class BarcodeProductActivity : AppCompatActivity() {

    private lateinit var codeInput: EditText
    private lateinit var resultText: TextView
    private lateinit var scannerContainer: View
    private lateinit var previewView: PreviewView
    private lateinit var scanStatus: TextView
    private lateinit var toggleScanButton: Button
    private lateinit var findButton: Button

    private var cameraProvider: ProcessCameraProvider? = null
    private var cameraExecutor: ExecutorService? = null

    private var scanning = false
    private var lookingUp = false

    private val codeDetected = AtomicBoolean(false)

    // Modo para devolver un código al formulario de productos.
    private var returnBarcode = false

    // Vinculación con el punto de venta Godot.
    private var scannerEndpoint: String? = null
    private var scannerPaired = false
    private var sendingBarcode = false

    private val barcodeScanner: BarcodeScanner by lazy {
        BarcodeScanning.getClient(
            BarcodeScannerOptions.Builder()
                .setBarcodeFormats(Barcode.FORMAT_ALL_FORMATS)
                .build()
        )
    }

    private val requestCameraPermission =
        registerForActivityResult(
            ActivityResultContracts.RequestPermission()
        ) { granted ->
            if (granted) {
                startScanner()
            } else {
                scanStatus.text =
                    "Permiso de cámara denegado. Ingresá el código manualmente."

                Toast.makeText(
                    this,
                    "Se necesita permiso de cámara para escanear",
                    Toast.LENGTH_SHORT
                ).show()
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        setContentView(R.layout.activity_barcode_product)

        returnBarcode = intent.getBooleanExtra("RETURN_BARCODE", false)

        ApiClient.restore(this)

        // Vistas
        codeInput = findViewById(R.id.edtBarcode)
        resultText = findViewById(R.id.txtBarcodeResult)
        scannerContainer = findViewById(R.id.scannerContainer)
        previewView = findViewById(R.id.previewView)
        scanStatus = findViewById(R.id.txtScanStatus)
        toggleScanButton = findViewById(R.id.btnToggleScan)
        findButton = findViewById(R.id.btnFindBarcode)

        // Activar / detener cámara
        toggleScanButton.setOnClickListener {
            if (scanning) {
                stopScanner()
            } else {
                requestCamera()
            }
        }

        // Buscar o devolver código manualmente
        findButton.setOnClickListener {

            val barcode = codeInput.text.toString().trim()

            if (returnBarcode) {
                devolverCodigo(barcode)
            } else {
                searchProduct(barcode)
            }
        }

        // Configuración del modo de asignación de código.
        if (returnBarcode) {

            findButton.text = "Usar este código"

            resultText.text =
                "Escaneá el código o ingresalo manualmente para asignarlo al producto."

            scanStatus.text =
                "Podés utilizar la cámara o ingresar el código manualmente."
        }

        findViewById<ImageButton>(R.id.btnBarcodeBack)
            .setOnClickListener {
                finish()
            }

        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)) {

            toggleScanButton.isEnabled = false

            scanStatus.text =
                "Este dispositivo no tiene cámara. Ingresá el código manualmente."
        }
    }

    // =========================================
    // PERMISOS Y CÁMARA
    // =========================================

    private fun requestCamera() {

        when {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.CAMERA
            ) == PackageManager.PERMISSION_GRANTED -> {
                startScanner()
            }

            else -> {
                requestCameraPermission.launch(
                    Manifest.permission.CAMERA
                )
            }
        }
    }

    private fun startScanner() {

        scanStatus.text = "Iniciando cámara…"

        val executor = cameraExecutor
            ?: Executors.newSingleThreadExecutor().also {
                cameraExecutor = it
            }

        val cameraFuture =
            ProcessCameraProvider.getInstance(this)

        cameraFuture.addListener({

            if (isDestroyed) return@addListener

            try {

                bindScanner(
                    cameraFuture.get(),
                    executor
                )

            } catch (e: Exception) {

                scanning = false

                toggleScanButton.text = "Activar cámara"

                scanStatus.text =
                    "No se pudo abrir la cámara: ${e.localizedMessage}"
            }

        }, ContextCompat.getMainExecutor(this))
    }

    private fun bindScanner(
        provider: ProcessCameraProvider,
        executor: ExecutorService
    ) {

        cameraProvider = provider

        val preview = Preview.Builder()
            .build()
            .also {
                it.setSurfaceProvider(previewView.surfaceProvider)
            }

        val analysis = ImageAnalysis.Builder()
            .setBackpressureStrategy(
                ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST
            )
            .build()

        analysis.setAnalyzer(
            executor,
            BarcodeAnalyzer(barcodeScanner) { value ->

                runOnUiThread {
                    onBarcodeDetected(value)
                }
            }
        )

        val cameraSelector =
            if (provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)) {
                CameraSelector.DEFAULT_BACK_CAMERA
            } else {
                CameraSelector.DEFAULT_FRONT_CAMERA
            }

        provider.unbindAll()

        provider.bindToLifecycle(
            this,
            cameraSelector,
            preview,
            analysis
        )

        codeDetected.set(false)

        scanning = true

        scannerContainer.visibility = View.VISIBLE

        toggleScanButton.text = "Detener escaneo"

        scanStatus.text =
            if (scannerPaired) {
                "Lector conectado. Escaneá los productos."
            } else {
                "Escaneando… apuntá al código de barras"
            }
    }

    private fun stopScanner() {

        cameraProvider?.unbindAll()

        codeDetected.set(true)

        scanning = false

        scannerContainer.visibility = View.GONE

        toggleScanButton.text = "Activar cámara"
    }

    // =========================================
    // DEVOLVER CÓDIGO AL FORMULARIO
    // =========================================

    private fun devolverCodigo(value: String) {

        if (value.isBlank()) {

            codeInput.error = "Ingresá o escaneá un código"

            return
        }

        val result = Intent().apply {
            putExtra("barcode", value)
        }

        setResult(
            RESULT_OK,
            result
        )

        finish()
    }

    // =========================================
    // PROCESAR CÓDIGO DETECTADO
    // =========================================

    private fun onBarcodeDetected(value: String) {

        codeInput.setText(value)

        // En el modo de venta, primero verificamos
        // si el código corresponde al QR de vinculación.
        if (!returnBarcode && tryPairScanner(value)) {
            return
        }

        // Si está vinculado al POS, enviar el código a Django.
        if (scannerPaired && !returnBarcode) {

            sendBarcodeToPos(value)

            return
        }

        // Modo de asignación de código a un producto.
        if (returnBarcode) {

            stopScanner()

            resultText.text = "Código detectado: $value"

            Toast.makeText(
                this,
                "Código detectado: $value",
                Toast.LENGTH_SHORT
            ).show()

            devolverCodigo(value)

            return
        }

        // Búsqueda tradicional de productos.
        stopScanner()

        resultText.text =
            "Código detectado: $value\nBuscando producto…"

        Toast.makeText(
            this,
            "Código detectado: $value",
            Toast.LENGTH_SHORT
        ).show()

        searchProduct(value)
    }

    // =========================================
    // VINCULAR LECTOR CON GODOT
    // =========================================

    private fun tryPairScanner(raw: String): Boolean {

        val payload = try {

            JSONObject(raw)

        } catch (e: Exception) {

            return false
        }

        val baseUrl = payload
            .optString("api_base_url", "")
            .trim()
            .trimEnd('/')

        val path = payload
            .optString("path", "")
            .trim()

        val method = payload
            .optString("method", "POST")
            .uppercase()

        if (
            baseUrl.isBlank() ||
            path.isBlank() ||
            method != "POST" ||
            !path.startsWith("/api/cajero/escaner/")
        ) {
            return false
        }

        val prefs = getSharedPreferences(
            "jugueteria",
            MODE_PRIVATE
        )

        val savedToken = prefs
            .getString("token", "")
            .orEmpty()

        if (savedToken.isBlank()) {

            codeDetected.set(false)

            scanStatus.text =
                "Iniciá sesión antes de vincular el lector."

            resultText.text =
                "No se pudo vincular: falta la sesión de usuario."

            Toast.makeText(
                this,
                "Iniciá sesión para usar el lector del punto de venta.",
                Toast.LENGTH_LONG
            ).show()

            return true
        }

        try {

            // El QR proporciona la dirección del backend.
            ApiClient.configureFromUrl(
                this,
                baseUrl
            )

        } catch (e: Exception) {

            codeDetected.set(false)

            resultText.text =
                "Dirección del backend inválida: ${e.localizedMessage}"

            return true
        }

        scannerEndpoint = baseUrl + path

        scannerPaired = true

        codeDetected.set(false)

        scannerContainer.visibility = View.VISIBLE

        toggleScanButton.text = "Detener escaneo"

        scanStatus.text =
            "Lector conectado. Escaneá los códigos de barras de los productos."

        resultText.text =
            "Conectado al punto de venta.\n" +
                    "Los productos escaneados se agregarán a la factura abierta en Godot."

        Toast.makeText(
            this,
            "Lector vinculado correctamente",
            Toast.LENGTH_LONG
        ).show()

        return true
    }

    // =========================================
    // ENVIAR CÓDIGO AL PUNTO DE VENTA
    // =========================================

    private fun sendBarcodeToPos(barcode: String) {

        if (sendingBarcode) {

            codeDetected.set(false)

            return
        }

        val endpoint = scannerEndpoint

        if (endpoint.isNullOrBlank()) {

            scannerPaired = false

            codeDetected.set(false)

            scanStatus.text =
                "Se perdió la vinculación. Volvé a escanear el QR de la caja."

            return
        }

        val token = getSharedPreferences(
            "jugueteria",
            MODE_PRIVATE
        ).getString("token", "").orEmpty()

        if (token.isBlank()) {

            scannerPaired = false

            codeDetected.set(false)

            scanStatus.text =
                "La sesión venció. Iniciá sesión y vinculá nuevamente."

            return
        }

        Log.d(
            "BarcodeProductActivity",
            "Enviando código al POS: $endpoint"
        )

        sendingBarcode = true

        scanStatus.text =
            "Enviando código $barcode al punto de venta…"

        ApiClient.api.sendScannerBarcode(
            endpoint,
            "Token $token",
            mapOf("codigo_barra" to barcode)
        ).enqueue(object : Callback<ApiMessage> {

            override fun onResponse(
                call: Call<ApiMessage>,
                response: Response<ApiMessage>
            ) {

                sendingBarcode = false

                if (response.isSuccessful) {

                    resultText.text =
                        "Código enviado: $barcode\n" +
                                "El producto se agregará automáticamente a la factura."

                    scanStatus.text =
                        "Lector conectado. Podés seguir escaneando."

                    Toast.makeText(
                        this@BarcodeProductActivity,
                        "Producto enviado a la caja",
                        Toast.LENGTH_SHORT
                    ).show()

                } else {

                    val detail =
                        response.errorBody()?.string()

                    resultText.text =
                        "No se pudo enviar el código $barcode."

                    scanStatus.text =
                        detail?.takeIf { it.isNotBlank() }
                            ?: "Error HTTP ${response.code()}. Verificá que la caja siga abierta."
                }

                // Habilita la lectura del siguiente producto.
                codeDetected.set(false)
            }

            override fun onFailure(
                call: Call<ApiMessage>,
                t: Throwable
            ) {

                sendingBarcode = false

                resultText.text =
                    "No se pudo conectar con el punto de venta."

                scanStatus.text =
                    t.localizedMessage
                        ?: "Error de conexión. Volvé a intentar."

                codeDetected.set(false)
            }
        })
    }

    // =========================================
    // BUSCAR PRODUCTO EN DJANGO
    // =========================================

    private fun searchProduct(value: String) {

        if (value.isBlank()) {

            codeInput.error =
                "Ingresá o escaneá un código"

            return
        }

        if (lookingUp) return

        lookingUp = true

        findButton.isEnabled = false

        resultText.text = "Buscando producto…"

        ApiClient.api.productByBarcode(value)
            .enqueue(object : Callback<ApiProduct> {

                override fun onResponse(
                    call: Call<ApiProduct>,
                    response: Response<ApiProduct>
                ) {

                    lookingUp = false

                    findButton.isEnabled = true

                    val product = response.body()

                    if (response.isSuccessful && product != null) {

                        resultText.text =
                            "${product.nombre}\n" +
                                    "Precio: $ ${product.precio}\n" +
                                    "Stock: ${product.stock}\n" +
                                    "ID: ${product.id}"

                        setResult(
                            RESULT_OK,
                            Intent().apply {

                                putExtra(
                                    "id",
                                    product.id.toString()
                                )

                                putExtra(
                                    "name",
                                    product.nombre
                                )

                                putExtra(
                                    "description",
                                    product.descripcion
                                )

                                putExtra(
                                    "price",
                                    product.precio
                                )

                                putExtra(
                                    "stock",
                                    product.stock
                                )
                            }
                        )

                        Toast.makeText(
                            this@BarcodeProductActivity,
                            "Producto cargado para la venta",
                            Toast.LENGTH_SHORT
                        ).show()

                        finish()

                    } else {

                        resultText.text =
                            "No se encontró un producto con ese código."

                        scanStatus.text =
                            "No se encontró el producto. Escaneá otro código o probá manualmente."
                    }
                }

                override fun onFailure(
                    call: Call<ApiProduct>,
                    t: Throwable
                ) {

                    lookingUp = false

                    findButton.isEnabled = true

                    resultText.text =
                        "No se pudo conectar: ${t.localizedMessage}"
                }
            })
    }

    // =========================================
    // DESTRUCCIÓN
    // =========================================

    override fun onDestroy() {

        stopScanner()

        cameraExecutor?.shutdown()

        barcodeScanner.close()

        super.onDestroy()
    }

    // =========================================
    // ANALIZADOR DE CÓDIGOS
    // =========================================

    private inner class BarcodeAnalyzer(
        private val scanner: BarcodeScanner,
        private val onDetected: (String) -> Unit
    ) : ImageAnalysis.Analyzer {

        @SuppressLint("UnsafeOptInUsageError")
        override fun analyze(imageProxy: ImageProxy) {

            val mediaImage = imageProxy.image

            if (
                mediaImage == null ||
                codeDetected.get()
            ) {

                imageProxy.close()

                return
            }

            val image = InputImage.fromMediaImage(
                mediaImage,
                imageProxy.imageInfo.rotationDegrees
            )

            scanner.process(image)
                .addOnSuccessListener { barcodes ->

                    val value = barcodes
                        .mapNotNull {
                            it.rawValue?.takeIf { code ->
                                code.isNotBlank()
                            }
                        }
                        .firstOrNull()

                    if (
                        value != null &&
                        codeDetected.compareAndSet(false, true)
                    ) {

                        onDetected(value)
                    }
                }
                .addOnCompleteListener {
                    imageProxy.close()
                }
        }
    }
}
