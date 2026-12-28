import 'reflect-metadata';
import { Controller, Get, Module } from '@nestjs/common';
import { january, start } from '@budgetmates/financial-engine';

@Controller('api/v1/demo')
export class DemoController {
  @Get('payday')
  payday() {
    return { currency: 'PHP', unit: 'centavos', cutoff: '2027-01-15', ...january(start()) };
  }
}

@Module({ controllers: [DemoController] })
export class AppModule {}
