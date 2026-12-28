*&---------------------------------------------------------------------*
*& Class ZCL_MM_PO_BAPI_GATEWAY
*&---------------------------------------------------------------------*
*& The only class that touches the SAP standard: BAPI_PO_CREATE1
*& plus BAPI_TRANSACTION_COMMIT / BAPI_TRANSACTION_ROLLBACK.
*&
*& The X-structures are the part newcomers miss. For every data
*& structure (POHEADER, POITEM, POSCHEDULE) the BAPI takes a
*& parallel X-structure (POHEADERX, POITEMX, POSCHEDULEX) whose
*& fields are flags: 'X' means "this field carries a value,
*& take it", blank means "ignore the data field". Filling
*& POITEM-NET_PRICE without POITEMX-NET_PRICE = 'X' silently
*& creates the order at the standard's proposed price. Every
*& field set below therefore sets its X flag in the same block.
*&
*& Honesty note: this class has NOT been activated or executed
*& in an SAP system (none is attached to this environment), so
*& the DDIC structure field names follow the published
*& BAPI_PO_CREATE1 interface from documentation and must be
*& confirmed on activation in a practice system. The
*& orchestration above it is what the tests cover.
*&---------------------------------------------------------------------*
CLASS zcl_mm_po_bapi_gateway DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES zif_mm_po_bapi_gateway.

ENDCLASS.


CLASS zcl_mm_po_bapi_gateway IMPLEMENTATION.

  METHOD zif_mm_po_bapi_gateway~create_po.
    DATA ls_header  TYPE bapimepoheader.
    DATA ls_headerx TYPE bapimepoheaderx.
    DATA lt_items   TYPE STANDARD TABLE OF bapimepoitem.
    DATA lt_itemsx  TYPE STANDARD TABLE OF bapimepoitemx.
    DATA lt_sched   TYPE STANDARD TABLE OF bapimeposchedule.
    DATA lt_schedx  TYPE STANDARD TABLE OF bapimeposchedulex.
    DATA lt_return  TYPE STANDARD TABLE OF bapiret2.
    DATA lv_po      TYPE bapimepoheader-po_number.

    ls_header-comp_code = is_payload-header-comp_code.
    ls_header-doc_type  = is_payload-header-doc_type.
    ls_header-vendor    = is_payload-header-vendor.
    ls_header-purch_org = is_payload-header-purch_org.
    ls_header-pur_group = is_payload-header-pur_group.
    ls_header-currency  = is_payload-header-currency.
    ls_header-doc_date  = is_payload-header-doc_date.

    ls_headerx-comp_code = 'X'.
    ls_headerx-doc_type  = 'X'.
    ls_headerx-vendor    = 'X'.
    ls_headerx-purch_org = 'X'.
    ls_headerx-pur_group = 'X'.
    ls_headerx-currency  = 'X'.
    ls_headerx-doc_date  = 'X'.

    LOOP AT is_payload-items INTO DATA(ls_item).
      APPEND VALUE bapimepoitem(
        po_item    = ls_item-item_no
        material   = ls_item-material
        plant      = ls_item-plant
        quantity   = ls_item-quantity
        po_unit    = ls_item-unit
        net_price  = ls_item-net_price
        price_unit = ls_item-price_unit ) TO lt_items.

      APPEND VALUE bapimepoitemx(
        po_item    = ls_item-item_no
        po_itemx   = 'X'
        material   = 'X'
        plant      = 'X'
        quantity   = 'X'
        po_unit    = 'X'
        net_price  = 'X'
        price_unit = 'X' ) TO lt_itemsx.

      " Delivery date and quantity live on the schedule line,
      " not the item: one schedule line per item here.
      APPEND VALUE bapimeposchedule(
        po_item       = ls_item-item_no
        sched_line    = 1
        delivery_date = ls_item-delivery_date
        quantity      = ls_item-quantity ) TO lt_sched.

      APPEND VALUE bapimeposchedulex(
        po_item       = ls_item-item_no
        sched_line    = 1
        po_itemx      = 'X'
        sched_linex   = 'X'
        delivery_date = 'X'
        quantity      = 'X' ) TO lt_schedx.
    ENDLOOP.

    CALL FUNCTION 'BAPI_PO_CREATE1'
      EXPORTING
        poheader         = ls_header
        poheaderx        = ls_headerx
        testrun          = iv_testrun
      IMPORTING
        exppurchaseorder = lv_po
      TABLES
        return           = lt_return
        poitem           = lt_items
        poitemx          = lt_itemsx
        poschedule       = lt_sched
        poschedulex      = lt_schedx.

    " sy-subrc is deliberately not consulted: BAPI_PO_CREATE1
    " reports rejection in the RETURN table, and the service
    " interprets it. This method only transports the result.
    rs_result-po_number = lv_po.
    LOOP AT lt_return INTO DATA(ls_return).
      APPEND VALUE zif_mm_po_bapi_gateway=>ty_return(
        msg_type   = ls_return-type
        msg_id     = ls_return-id
        msg_number = ls_return-number
        message    = ls_return-message
        parameter  = ls_return-parameter
        row        = ls_return-row )
        TO rs_result-returns.
    ENDLOOP.
  ENDMETHOD.

  METHOD zif_mm_po_bapi_gateway~commit.
    DATA lt_return TYPE STANDARD TABLE OF bapiret2.

    " WAIT = 'X': do not return before the update task has
    " finished, so a failed update is visible to the caller
    " instead of surfacing later in SM13.
    CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
      EXPORTING
        wait   = 'X'
      TABLES
        return = lt_return.

    LOOP AT lt_return INTO DATA(ls_return).
      APPEND VALUE zif_mm_po_bapi_gateway=>ty_return(
        msg_type   = ls_return-type
        msg_id     = ls_return-id
        msg_number = ls_return-number
        message    = ls_return-message
        parameter  = ls_return-parameter
        row        = ls_return-row )
        TO rt_returns.
    ENDLOOP.
  ENDMETHOD.

  METHOD zif_mm_po_bapi_gateway~rollback.
    DATA lt_return TYPE STANDARD TABLE OF bapiret2.

    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'
      TABLES
        return = lt_return.

    LOOP AT lt_return INTO DATA(ls_return).
      APPEND VALUE zif_mm_po_bapi_gateway=>ty_return(
        msg_type   = ls_return-type
        msg_id     = ls_return-id
        msg_number = ls_return-number
        message    = ls_return-message
        parameter  = ls_return-parameter
        row        = ls_return-row )
        TO rt_returns.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
