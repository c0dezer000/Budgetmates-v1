import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.js';
async function main() {
 const app=await NestFactory.create(AppModule);
 await app.listen(3100,'127.0.0.1');
}
void main();
