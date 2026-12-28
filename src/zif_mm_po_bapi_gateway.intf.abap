*&---------------------------------------------------------------------*
*& Interface ZIF_MM_PO_BAPI_GATEWAY
*&---------------------------------------------------------------------*
*& The single seam between the purchase-order creation rules and
*& the SAP standard. Everything above this interface (validator,
*& mapper, service, ABAP Unit tests) speaks in plain Z types and
*& never calls a function module directly; everything below it
*& (ZCL_MM_PO_BAPI_GATEWAY) is the only place that knows
*& BAPI_PO_CREATE1, its X-structures and BAPIRET2 field names.
*&
*& Why an interface for one BAPI: a BAPI call is a side effect on
*& a system this project cannot run against, so the orchestration
*& (test-run first, commit only on success, rollback on error)
*& must be testable with a fake. Same idea as injecting a client
*& in Python instead of calling requests.post inside the rule.
*&---------------------------------------------------------------------*
INTERFACE zif_mm_po_bapi_gateway
  PUBLIC.

  " One BAPIRET2 row, flattened to Z types. msg_type is the
  " BAPIRET2-TYPE letter: S success, I info, W warning,
  " E error, A abort. The interpreter decides what each means;
  " this interface only transports them, uninterpreted.
  TYPES: BEGIN OF ty_return,
           msg_type   TYPE c LENGTH 1,
           msg_id     TYPE string,
           msg_number TYPE string,
           message    TYPE string,
           parameter  TYPE string,
           row        TYPE i,
         END OF ty_return.
  TYPES ty_returns TYPE STANDARD TABLE OF ty_return
        WITH DEFAULT KEY.

  TYPES: BEGIN OF ty_header,
           doc_type  TYPE string,
           vendor    TYPE string,
           purch_org TYPE string,
           pur_group TYPE string,
           comp_code TYPE string,
           currency  TYPE string,
           doc_date  TYPE d,
         END OF ty_header.

  TYPES: BEGIN OF ty_item,
           item_no       TYPE i,
           material      TYPE string,
           plant         TYPE string,
           quantity      TYPE p LENGTH 8 DECIMALS 3,
           unit          TYPE string,
           net_price     TYPE p LENGTH 8 DECIMALS 2,
           price_unit    TYPE i,
           delivery_date TYPE d,
         END OF ty_item.
  TYPES ty_items TYPE STANDARD TABLE OF ty_item
        WITH DEFAULT KEY.

  TYPES: BEGIN OF ty_payload,
           header TYPE ty_header,
           items  TYPE ty_items,
         END OF ty_payload.

  TYPES: BEGIN OF ty_result,
           po_number TYPE string,
           returns   TYPE ty_returns,
         END OF ty_result.

  " iv_testrun = abap_true maps to BAPI_PO_CREATE1-TESTRUN:
  " SAP runs the same checks and returns the same BAPIRET2
  " table, but persists nothing. It is a dry-run inside the
  " standard, not a simulation invented here.
  METHODS create_po
    IMPORTING
      is_payload       TYPE ty_payload
      iv_testrun       TYPE abap_bool
    RETURNING
      VALUE(rs_result) TYPE ty_result.

  " Explicit transaction control. A BAPI that creates a document
  " does NOT commit by itself: without BAPI_TRANSACTION_COMMIT
  " the LUW is lost at the end of the session, and with a blind
  " COMMIT after an error return, half a document can persist.
  " Both calls live behind this interface so the service - and
  " its tests - decide exactly when each one fires.
  METHODS commit
    RETURNING
      VALUE(rt_returns) TYPE ty_returns.

  METHODS rollback
    RETURNING
      VALUE(rt_returns) TYPE ty_returns.

ENDINTERFACE.
