import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["video", "canvas", "skuInput", "result", "productInfo", "errorMessage", "successMessage"]

  connect() {
    this.stream = null
    this.barcodeDetector = null
    this.scanning = false

    // Check if BarcodeDetector API is available
    if ("BarcodeDetector" in window) {
      this.barcodeDetector = new BarcodeDetector({
        formats: ["code_128", "ean_13", "ean_8", "code_39", "qr_code"]
      })
    }
  }

  disconnect() {
    this.stopCamera()
  }

  async startCamera() {
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: "environment" }
      })

      this.stream = stream
      if (this.hasVideoTarget) {
        this.videoTarget.srcObject = stream
        await this.videoTarget.play()
        this.scanning = true
        this.scanLoop()
      }
    } catch (error) {
      this.showError("Camera access denied or not available. Please use manual entry.")
      console.error("Camera error:", error)
    }
  }

  stopCamera() {
    if (this.stream) {
      this.stream.getTracks().forEach(track => track.stop())
      this.stream = null
      this.scanning = false
    }
  }

  async scanLoop() {
    if (!this.scanning || !this.barcodeDetector || !this.hasVideoTarget || !this.hasCanvasTarget) {
      return
    }

    const video = this.videoTarget
    const canvas = this.canvasTarget
    const context = canvas.getContext("2d")

    if (video.readyState === video.HAVE_ENOUGH_DATA) {
      canvas.width = video.videoWidth
      canvas.height = video.videoHeight
      context.drawImage(video, 0, 0, canvas.width, canvas.height)

      try {
        const barcodes = await this.barcodeDetector.detect(canvas)
        if (barcodes.length > 0) {
          const barcode = barcodes[0]
          this.handleBarcode(barcode.rawValue)
          return
        }
      } catch (error) {
        console.error("Barcode detection error:", error)
      }
    }

    requestAnimationFrame(() => this.scanLoop())
  }

  handleBarcode(sku) {
    this.stopCamera()
    if (this.hasSkuInputTarget) {
      this.skuInputTarget.value = sku
    }
    this.lookupProduct(sku)
  }

  handleKeyPress(event) {
    if (event.key === "Enter") {
      event.preventDefault()
      this.lookupManual()
    }
  }

  lookupManual() {
    if (this.hasSkuInputTarget) {
      this.lookupProduct(this.skuInputTarget.value)
    }
  }

  async lookupProduct(sku) {
    if (!sku || sku.trim() === "") {
      this.showError("Please enter a SKU")
      return
    }

    this.clearMessages()

    try {
      const response = await fetch("/inventory/lookup", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]').content
        },
        body: JSON.stringify({ sku: sku.trim() })
      })

      const data = await response.json()

      if (data.found && data.product) {
        this.displayProduct(data.product)
      } else {
        this.showProductNotFound(sku)
      }
    } catch (error) {
      this.showError("Error looking up product: " + error.message)
      console.error("Lookup error:", error)
    }
  }

  displayProduct(product) {
    if (this.hasProductInfoTarget) {
      this.productInfoTarget.innerHTML = `
        <div class="product-details">
          <h3>${this.escapeHtml(product.name)}</h3>
          <p><strong>SKU:</strong> ${this.escapeHtml(product.sku)}</p>
          <p><strong>Stock:</strong> <span id="stock-${product.id}">${product.stock}</span></p>
          <div class="actions">
            <button data-action="click->inventory-scanner#pick" data-product-id="${product.id}" class="btn-pick">Pick (-1)</button>
            <button data-action="click->inventory-scanner#restock" data-product-id="${product.id}" class="btn-restock">Restock (+1)</button>
          </div>
        </div>
      `
      this.productInfoTarget.style.display = "block"
      this.currentProduct = product
    }
  }

  showProductNotFound(sku) {
    if (this.hasProductInfoTarget) {
      this.productInfoTarget.innerHTML = `
        <div class="product-not-found">
          <p>Product with SKU "${this.escapeHtml(sku)}" not found.</p>
          <div id="create-product-form">
            <h4>Create Product</h4>
            <input type="text" id="product-name" placeholder="Product Name" />
            <input type="text" id="product-sku" value="${this.escapeHtml(sku)}" readonly />
            <button data-action="click->inventory-scanner#createProduct" class="btn-create">Create Product</button>
          </div>
        </div>
      `
      this.productInfoTarget.style.display = "block"
    }
  }

  async pick(event) {
    const productId = event.currentTarget.dataset.productId
    await this.adjustStock(productId, -1, "picked")
  }

  async restock(event) {
    const productId = event.currentTarget.dataset.productId
    await this.adjustStock(productId, 1, "restock")
  }

  async adjustStock(productId, change, reason) {
    this.clearMessages()

    try {
      const response = await fetch(`/inventory/${productId}/adjust`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]').content
        },
        body: JSON.stringify({ change: change, reason: reason })
      })

      const data = await response.json()

      if (data.success) {
        this.showSuccess(`Stock updated successfully. New stock: ${data.product.stock}`)
        const stockElement = document.getElementById(`stock-${productId}`)
        if (stockElement) {
          stockElement.textContent = data.product.stock
        }
        this.currentProduct = data.product
      } else {
        this.showError(data.error || "Failed to adjust stock")
      }
    } catch (error) {
      this.showError("Error adjusting stock: " + error.message)
      console.error("Adjust error:", error)
    }
  }

  async createProduct(event) {
    event.preventDefault()
    const nameInput = document.getElementById("product-name")
    const skuInput = document.getElementById("product-sku")

    if (!nameInput || !skuInput) return

    const name = nameInput.value.trim()
    const sku = skuInput.value.trim()

    if (!name) {
      this.showError("Product name is required")
      return
    }

    this.clearMessages()

    try {
      const response = await fetch("/products", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]').content
        },
        body: JSON.stringify({
          product: {
            name: name,
            sku: sku,
            stock: 0
          }
        })
      })

      const data = await response.json()

      if (response.ok && data.id) {
        this.showSuccess("Product created successfully")
        this.lookupProduct(sku)
      } else {
        this.showError(data.errors ? data.errors.join(", ") : "Failed to create product")
      }
    } catch (error) {
      this.showError("Error creating product: " + error.message)
      console.error("Create error:", error)
    }
  }

  showError(message) {
    if (this.hasErrorMessageTarget) {
      this.errorMessageTarget.textContent = message
      this.errorMessageTarget.style.display = "block"
    }
    if (this.hasSuccessMessageTarget) {
      this.successMessageTarget.style.display = "none"
    }
  }

  showSuccess(message) {
    if (this.hasSuccessMessageTarget) {
      this.successMessageTarget.textContent = message
      this.successMessageTarget.style.display = "block"
    }
    if (this.hasErrorMessageTarget) {
      this.errorMessageTarget.style.display = "none"
    }
  }

  clearMessages() {
    if (this.hasErrorMessageTarget) {
      this.errorMessageTarget.style.display = "none"
    }
    if (this.hasSuccessMessageTarget) {
      this.successMessageTarget.style.display = "none"
    }
  }

  escapeHtml(text) {
    const div = document.createElement("div")
    div.textContent = text
    return div.innerHTML
  }
}

