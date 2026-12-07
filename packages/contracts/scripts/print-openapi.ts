import { allRoutes, generateOpenApi } from '../src/index';

const doc = generateOpenApi(allRoutes, {
  title: 'VandyGo API',
  version: '0.0.0',
  serverUrl: 'https://api.vandygo.com',
});
console.log(JSON.stringify(doc, null, 2));
