package com.example.jugueteria

import androidx.activity.ComponentActivity
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone
import retrofit2.Call
import retrofit2.Callback
import retrofit2.Response

/** Repositorio de acceso al backend Django. Todas las operaciones HTTP usan Retrofit. */
data class Client(val id: String, val userId: String, val name: String, val email: String, val phone: String)

class DjangoRepository(private val activity: ComponentActivity) {
    private fun token(): String = activity.getSharedPreferences("jugueteria", 0).getString("token", "") ?: ""
    private fun authHeader(): String = "Token ${token()}"
    fun getCurrentUserId(): String? = activity.getSharedPreferences("jugueteria", 0).getString("username", null)
    fun getCurrentUserEmail(): String? = null
    fun getCurrentUserName(): String? = getCurrentUserId()
    fun logout() { activity.getSharedPreferences("jugueteria", 0).edit().remove("token").remove("username").remove("role").apply() }
    fun getCurrentUser(): Any? = if (token().isBlank()) null else getCurrentUserId()

    fun registerWithEmail(email: String, password: String, onFinish: (Boolean, Exception?) -> Unit) {
        ApiClient.api.register(mapOf("username" to email, "email" to email, "password" to password)).enqueue(object : Callback<Map<String, Any>> {
            override fun onResponse(call: Call<Map<String, Any>>, response: Response<Map<String, Any>>) { onFinish(response.isSuccessful, if (response.isSuccessful) null else Exception("No se pudo registrar el usuario (${response.code()})")) }
            override fun onFailure(call: Call<Map<String, Any>>, t: Throwable) = onFinish(false, Exception(t.message ?: "Error de conexión"))
        })
    }
    fun loginWithEmail(email: String, password: String, onFinish: (Boolean, Exception?) -> Unit) {
        ApiClient.api.login(ApiLoginRequest(email, password)).enqueue(object : Callback<ApiLoginResponse> {
            override fun onResponse(call: Call<ApiLoginResponse>, response: Response<ApiLoginResponse>) {
                val b = response.body(); if (response.isSuccessful && !b?.token.isNullOrBlank()) {
                    activity.getSharedPreferences("jugueteria", 0).edit().putString("token", b!!.token).putString("username", b.usuario ?: email).putString("role", b.role ?: "cajero").apply(); onFinish(true, null)
                } else onFinish(false, Exception(b?.error ?: "Credenciales incorrectas"))
            }
            override fun onFailure(call: Call<ApiLoginResponse>, t: Throwable) = onFinish(false, Exception(t.message ?: "Error de conexión"))
        })
    }
    fun createUserDocument(onFinish: (Boolean, Exception?) -> Unit) = onFinish(true, null)

    private fun mapProduct(p: ApiProduct) = Product(
        p.id.toString(), "", p.nombre, p.descripcion, p.categoria ?: "",
        p.precio, p.stock, p.codigo_barra ?: "", p.precio_costo,
        p.ganancia_porcentual, p.iva
    )

    companion object {
        /** Las pantallas piden páginas chicas en vez de todo el catálogo. */
        const val PRODUCT_PAGE_SIZE = 50
    }

    /** Devuelve una página y el total real (viene en el header X-Total-Count). */
    fun getProductsPage(search: String, offset: Int, onFinish: (List<Product>, Int, Exception?) -> Unit) {
        val query = if (search.isBlank()) null else search.trim()
        ApiClient.api.products(query, PRODUCT_PAGE_SIZE, offset).enqueue(object : Callback<List<ApiProduct>> {
            override fun onResponse(call: Call<List<ApiProduct>>, response: Response<List<ApiProduct>>) {
                if (!response.isSuccessful) {
                    onFinish(emptyList(), 0, Exception("Error consultando productos (${response.code()})"))
                    return
                }
                val items = response.body().orEmpty().map(::mapProduct)
                val total = response.headers()["X-Total-Count"]?.toIntOrNull() ?: items.size
                onFinish(items, total, null)
            }
            override fun onFailure(call: Call<List<ApiProduct>>, t: Throwable) =
                onFinish(emptyList(), 0, Exception(t.message ?: "Error de conexión"))
        })
    }

    fun searchProducts(query: String, onFinish: (List<Product>, Exception?) -> Unit) {
        getProductsPage(query, 0) { products, _, error -> onFinish(products, error) }
    }

    fun getProducts(onFinish: (List<Product>, Exception?) -> Unit) {
        getProductsPage("", 0) { products, _, error -> onFinish(products, error) }
    }

    /** Para el contador del inicio: 1 solo producto y el total del header. */
    fun getProductsCount(onFinish: (Int, Exception?) -> Unit) {
        ApiClient.api.products(limit = 1, offset = 0).enqueue(object : Callback<List<ApiProduct>> {
            override fun onResponse(call: Call<List<ApiProduct>>, response: Response<List<ApiProduct>>) {
                if (!response.isSuccessful) {
                    onFinish(0, Exception("Error consultando productos (${response.code()})"))
                    return
                }
                val total = response.headers()["X-Total-Count"]?.toIntOrNull() ?: response.body().orEmpty().size
                onFinish(total, null)
            }
            override fun onFailure(call: Call<List<ApiProduct>>, t: Throwable) =
                onFinish(0, Exception(t.message ?: "Error de conexión"))
        })
    }

    /** Consulta puntual por id: antes descargaba todo el listado y buscaba adentro. */
    fun getProductById(id: String, onFinish: (Product?, Exception?) -> Unit) {
        ApiClient.api.product(authHeader(), id).enqueue(object : Callback<ApiProduct> {
            override fun onResponse(call: Call<ApiProduct>, response: Response<ApiProduct>) {
                onFinish(
                    response.body()?.let(::mapProduct),
                    if (response.isSuccessful) null else Exception("Error consultando producto (${response.code()})")
                )
            }
            override fun onFailure(call: Call<ApiProduct>, t: Throwable) = onFinish(null, Exception(t.message ?: "Error de conexión"))
        })
    }
    fun addProduct(product: Product, onFinish: (Boolean, Exception?) -> Unit) {
        val body = mapOf(
            "descripcion" to product.name,
            "precio_costo" to product.costPrice,
            "ganancia_porcentual" to product.profitPercent,
            "iva" to product.vatPercent,
            "stock" to product.stock,
            "familia" to product.category,
            "codigo_barra" to product.barcode
        )
        ApiClient.api.createProduct(authHeader(), body).enqueue(object : Callback<ApiProduct> {
            override fun onResponse(call: Call<ApiProduct>, response: Response<ApiProduct>) =
                onFinish(response.isSuccessful, if (response.isSuccessful) null else Exception("Error creando producto (${response.code()})"))
            override fun onFailure(call: Call<ApiProduct>, t: Throwable) = onFinish(false, Exception(t.message ?: "Error de conexión"))
        })
    }
    fun updateProduct(productId: String, product: Product, onFinish: (Boolean, Exception?) -> Unit) {
        val body = mapOf(
            "descripcion" to product.name,
            "precio_costo" to product.costPrice,
            "ganancia_porcentual" to product.profitPercent,
            "iva" to product.vatPercent,
            "stock" to product.stock,
            "familia" to product.category,
            "codigo_barra" to product.barcode
        )
        ApiClient.api.updateProduct(authHeader(), productId, body).enqueue(object : Callback<ApiProduct> {
            override fun onResponse(call: Call<ApiProduct>, response: Response<ApiProduct>) =
                onFinish(response.isSuccessful, if (response.isSuccessful) null else Exception("Error actualizando producto (${response.code()})"))
            override fun onFailure(call: Call<ApiProduct>, t: Throwable) = onFinish(false, Exception(t.message ?: "Error de conexión"))
        })
    }
    fun deleteProduct(productId: String, onFinish: (Boolean, Exception?) -> Unit) {
        ApiClient.api.deleteProduct(authHeader(), productId).enqueue(object : Callback<Void> {
            override fun onResponse(call: Call<Void>, response: Response<Void>) = onFinish(response.isSuccessful, if (response.isSuccessful) null else Exception("Error eliminando producto (${response.code()})"))
            override fun onFailure(call: Call<Void>, t: Throwable) = onFinish(false, Exception(t.message ?: "Error de conexión"))
        })
    }
    fun addSale(sale: Sale, onFinish: (Boolean, String?, Exception?) -> Unit) {
        val body = ApiSaleRequest(sale.items.map { ApiSaleItem(it.product.id.toIntOrNull() ?: -1, it.quantity, it.product.price) }, sale.total, getCurrentUserId())
        ApiClient.api.createSale(authHeader(), body).enqueue(object : Callback<ApiSaleResponse> {
            override fun onResponse(call: Call<ApiSaleResponse>, response: Response<ApiSaleResponse>) { val b=response.body(); onFinish(response.isSuccessful, b?.id?.toString(), if(response.isSuccessful) null else Exception("Error registrando venta (${response.code()})")) }
            override fun onFailure(call: Call<ApiSaleResponse>, t: Throwable) = onFinish(false, null, Exception(t.message ?: "Error de conexión"))
        })
    }
    private fun parseSaleDate(raw: String?): Long {
        if (raw.isNullOrBlank()) return 0L
        val cleaned = raw.replace(' ', 'T').substringBefore('+').substringBefore('Z').substringBefore('.')
        return try {
            val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US)
            format.timeZone = TimeZone.getTimeZone("UTC")
            format.parse(cleaned)?.time ?: 0L
        } catch (_: Exception) {
            raw.toLongOrNull() ?: 0L
        }
    }

    private fun mapSale(s: ApiSaleResponse): Sale {
        val items = s.items.map { i -> SaleItem(Product(i.producto_id.toString(), "", i.nombre, "", "", i.precio_unitario, 0), i.cantidad) }
        return Sale(s.id.toString(), s.userId ?: "", "", s.clientName ?: "", parseSaleDate(s.date), items, s.total)
    }

    fun getSales(onFinish: (List<Sale>, Exception?) -> Unit) {
        ApiClient.api.sales(authHeader()).enqueue(object : Callback<List<ApiSaleResponse>> {
            override fun onResponse(call: Call<List<ApiSaleResponse>>, response: Response<List<ApiSaleResponse>>) { onFinish(if(response.isSuccessful) response.body().orEmpty().map(::mapSale) else emptyList(), if(response.isSuccessful) null else Exception("Error consultando facturas (${response.code()})")) }
            override fun onFailure(call: Call<List<ApiSaleResponse>>, t: Throwable) = onFinish(emptyList(), Exception(t.message ?: "Error de conexión"))
        })
    }

    /** filtra en el backend: periodo = dia|mes|anio, value = YYYY-MM-DD | YYYY-MM | YYYY. */
    fun getSalesFiltered(period: String?, value: String?, onFinish: (List<Sale>, Exception?) -> Unit) {
        ApiClient.api.sales(
            token = authHeader(),
            period = period,
            date = if (period == "dia") value else null,
            month = if (period == "mes") value else null,
            year = if (period == "anio") value else null
        ).enqueue(object : Callback<List<ApiSaleResponse>> {
            override fun onResponse(call: Call<List<ApiSaleResponse>>, response: Response<List<ApiSaleResponse>>) {
                if (response.isSuccessful) onFinish(response.body().orEmpty().map(::mapSale), null)
                else onFinish(emptyList(), Exception("Error consultando facturas (${response.code()})"))
            }
            override fun onFailure(call: Call<List<ApiSaleResponse>>, t: Throwable) =
                onFinish(emptyList(), Exception(t.message ?: "Error de conexión"))
        })
    }
    fun getSale(saleId: String, onFinish: (Sale?, Exception?) -> Unit) {
        ApiClient.api.sale(authHeader(), saleId).enqueue(object : Callback<ApiSaleResponse> {
            override fun onResponse(call: Call<ApiSaleResponse>, response: Response<ApiSaleResponse>) { onFinish(if(response.isSuccessful) response.body()?.let(::mapSale) else null, if(response.isSuccessful) null else Exception("Factura no encontrada")) }
            override fun onFailure(call: Call<ApiSaleResponse>, t: Throwable) = onFinish(null, Exception(t.message ?: "Error de conexión"))
        })
    }
    fun getClients(onFinish: (List<Client>, Exception?) -> Unit) = onFinish(emptyList(), null)
}
