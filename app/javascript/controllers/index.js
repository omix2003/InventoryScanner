// Import and register all your controllers from the importmap under controllers/*

import { application } from "controllers/application"
import InventoryScannerController from "./inventory_scanner_controller"

application.register("inventory-scanner", InventoryScannerController)
