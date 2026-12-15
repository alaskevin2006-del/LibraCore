"""Validate real responses against the implementation's OpenAPI contract."""
import copy
import re
import jsonschema
import yaml


class Contract:
    def __init__(self, path):
        self.spec = yaml.safe_load(path.read_text())
        self.seen = set()
        def nullable(node):
            if isinstance(node, dict):
                if node.pop('nullable', False) and 'type' in node:
                    node['type'] = [node['type'], 'null']
                for child in node.values():
                    nullable(child)
            elif isinstance(node, list):
                for child in node:
                    nullable(child)
        nullable(self.spec)

    def validate(self, path, method, status, body):
        path = path.split('?', 1)[0]
        routes = self.spec['paths']
        candidate = path if path in routes else next((p for p in routes if re.fullmatch(re.sub(r'\{[^}]+\}', '[^/]+', p), path)), None)
        if candidate is None:
            return
        operation = routes[candidate].get(method.lower())
        if not operation:
            return
        self.seen.add((candidate, method.lower()))
        response = operation['responses'].get(str(status))
        assert response is not None, f'Undocumented HTTP {status}: {method} {candidate}'
        if '$ref' in response:
            response = self.spec['components']['responses'][response['$ref'].split('/')[-1]]
        content = response.get('content', {})
        if not content:
            return
        schema = copy.deepcopy(next(iter(content.values()))['schema'])
        schema['components'] = self.spec['components']
        jsonschema.Draft4Validator(schema).validate(body)
