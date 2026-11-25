import { RideService } from './ride.service';

// The repository returns pg rows: DATE columns arrive as a local-midnight
// Date and the detail query aliases precio_total_sin_impuesto as subtotal.
type RideData = {
  detalles: { subtotalFormato: string }[];
  fechaEmisionFormato: string;
  fechaAutorizacionFormato: string;
  resumen: { label: string; value: string }[];
  resumenFilas: number;
  emisorLeyendas: { texto: string }[];
};

const buildService = (overrides: Record<string, unknown> = {}) => {
  const comprobante = {
    id: 'c1',
    clave_acceso: '2411202601110504347300120030010000000051234567811',
    tipo_comprobante: '01',
    ambiente: '1',
    establecimiento: '003',
    punto_emision: '001',
    secuencial: '000000005',
    fecha_emision: new Date(2026, 10, 24),
    fecha_autorizacion: new Date(2026, 10, 24, 19, 1, 22),
    subtotal: '12.00',
    total_descuento: '0.50',
    propina: '0',
    total: '13.80',
    ...overrides,
  };
  const repository = {
    findComprobanteConDetalles: jest.fn().mockResolvedValue(comprobante),
    findDetallesByComprobanteId: jest.fn().mockResolvedValue([
      {
        id: 'd1',
        codigo_principal: 'P1',
        descripcion: 'Pincho de prueba',
        cantidad: '2.000000',
        precio_unitario: '5.000000',
        descuento: '0.00',
        subtotal: '10.00',
      },
    ]),
    findTotalesByComprobanteId: jest.fn().mockResolvedValue([
      {
        codigo: '2',
        codigo_porcentaje: '4',
        tarifa: '15',
        base_imponible: '12.00',
        valor: '1.80',
      },
    ]),
    findImpuestosByComprobanteId: jest.fn().mockResolvedValue([]),
    findPagosByComprobanteId: jest.fn().mockResolvedValue([]),
    findInfoAdicionalByComprobanteId: jest.fn().mockResolvedValue([]),
  };
  const pdfService = {
    generatePDF: jest.fn().mockResolvedValue(Buffer.from('pdf')),
  };
  const templateService = {
    findTemplate: jest.fn().mockReturnValue('/templates/ride'),
  };
  const service = new RideService(
    pdfService as never,
    templateService as never,
    repository as never,
  );
  const rideData = async () => {
    await service.generarRide(comprobante.clave_acceso);
    const calls = pdfService.generatePDF.mock.calls as [RideData, string][];
    return calls[0][0];
  };
  return { rideData };
};

describe('RideService', () => {
  it('shows each line subtotal (precio total sin impuesto)', async () => {
    const data = await buildService().rideData();
    expect(data.detalles[0].subtotalFormato).toBe('$10.00');
  });

  it('shows the issue date without a time, since the SRI field is a date', async () => {
    const data = await buildService().rideData();
    expect(data.fechaEmisionFormato).toBe('24/11/2026');
  });

  it('keeps the authorization date and time', async () => {
    const data = await buildService().rideData();
    expect(data.fechaAutorizacionFormato).toBe('24/11/2026 19:01:22');
  });

  it('leaves the issue date empty when it is missing', async () => {
    const data = await buildService({ fecha_emision: null }).rideData();
    expect(data.fechaEmisionFormato).toBe('');
  });

  it('lists the totals summary rows shown beside the additional information', async () => {
    const data = await buildService().rideData();
    expect(data.resumen).toEqual([
      { label: 'TOTAL DESCUENTO', value: '$0.50' },
      { label: 'IVA 15% (base $12.00)', value: '$1.80' },
      { label: 'PROPINA', value: '$0.00' },
    ]);
    // Plus the fixed SUBTOTAL SIN IMPUESTOS and VALOR TOTAL rows.
    expect(data.resumenFilas).toBe(5);
  });

  it('shows no issuer legends when none applies', async () => {
    const data = await buildService().rideData();
    expect(data.emisorLeyendas).toEqual([]);
  });

  it('shows the issuer legends that apply', async () => {
    const data = await buildService({
      contribuyente_especial: '12345',
      agente_retencion: true,
      contribuyente_rimpe: true,
    }).rideData();
    expect(data.emisorLeyendas).toEqual([
      { texto: 'Contribuyente especial Nro. 12345' },
      { texto: 'Agente de retención' },
      { texto: 'Contribuyente régimen RIMPE' },
    ]);
  });
});
